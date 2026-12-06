"""Starts each host in a known state for the behavior tests.

The headless CLI reads tests/fixtures/notes.json, the same notes the apps start from. A live host is
relaunched for each journey with its debug launch options: open the debug socket, reset the stored
notes to the samples, and fail the next N saves.
"""
import atexit
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

from tools.reflex import DEFAULT_FIXTURE, LIVE_PORTS, ROOT, built_product, headless_command, request_live

# Seatbelt kills the child on denied network operations, including caught HTTP failures.
SANDBOX = [
    "/usr/bin/sandbox-exec",
    "-p",
    "(version 1) (allow default) (deny network* (with send-signal SIGKILL))",
]
BUNDLE_ID = "net.maxpax.starter"
APP_NAME = "Starter"
READY_TIMEOUT = float(os.environ.get("REFLEX_READY_TIMEOUT", "60"))
LS = b'{"command":"ls"}'


def port_answers(port):
    try:
        request_live(port, LS, timeout=2)
        return True
    except OSError:
        return False


def wait_until(condition, timeout, message):
    deadline = time.monotonic() + timeout
    while not condition():
        if time.monotonic() > deadline:
            raise TimeoutError(message)
        time.sleep(0.25)


class Headless:
    """The reflex-cli process: one per journey, NDJSON over stdin and stdout."""

    name = "cli"

    def __init__(self):
        if sys.platform == "darwin":
            self.prefix = SANDBOX
            probe = subprocess.run(
                SANDBOX + [sys.executable, "-c", "import socket; socket.create_connection(('127.0.0.1', 1))"],
                capture_output=True,
                timeout=5,
            )
            if probe.returncode != -signal.SIGKILL:
                raise RuntimeError(f"Network guard did not kill the probe: {probe.stderr.decode()}")
        elif os.environ.get("REFLEX_UNSANDBOXED") == "1":
            self.prefix = []
        else:
            raise RuntimeError("The offline CLI runner needs macOS Seatbelt. Set REFLEX_UNSANDBOXED=1 to run without it.")

    def run(self, lines, save_failures):
        fixture = json.loads(DEFAULT_FIXTURE.read_text(encoding="utf-8"))
        fixture["saveFailures"] = save_failures
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fixture.json"
            path.write_text(json.dumps(fixture), encoding="utf-8")
            result = subprocess.run(
                self.prefix + headless_command(path),
                input="".join(line + "\n" for line in lines),
                text=True,
                encoding="utf-8",
                capture_output=True,
                timeout=20,
            )
        if result.returncode != 0:
            raise RuntimeError(f"cli exited with {result.returncode}: {result.stderr}\n{result.stdout}")
        return result.stdout.splitlines()


class Live:
    """A running app reached through its debug socket. Subclasses launch and stop the app."""

    def __init__(self, name):
        self.name = name
        self.port = LIVE_PORTS[name]

    def run(self, lines, save_failures):
        self.stop()
        wait_until(lambda: not port_answers(self.port), 15, f"{self.name}: another app still answers on {self.port}")
        self.start(save_failures)
        try:
            wait_until(lambda: port_answers(self.port), READY_TIMEOUT, f"{self.name}: no debug socket on {self.port}")
            return [request_live(self.port, line.encode("utf-8")).decode("utf-8") for line in lines]
        finally:
            self.stop()

    @staticmethod
    def arguments(save_failures):
        return ["--reflex-debug", "--reflex-reset", "--reflex-save-failures", str(save_failures)]


# reflex:if macos linux windows
class Process(Live):
    """A desktop app started as a child process."""

    def __init__(self, name, binary):
        super().__init__(name)
        self.binary = binary
        self.process = None

    def start(self, save_failures):
        self.process = subprocess.Popen([str(self.binary), *self.arguments(save_failures)])

    def stop(self):
        if self.process is not None:
            self.process.terminate()
            self.process.wait(timeout=15)
            self.process = None


# reflex:end
# reflex:if ios
class Simulator(Live):
    """The iOS app on a booted simulator, which shares the Mac's loopback interface.

    REFLEX_SIMULATOR picks the simulator by UDID when more than one is booted.
    """

    def __init__(self):
        super().__init__("ios")
        self.device = os.environ.get("REFLEX_SIMULATOR", "booted")

    def start(self, save_failures):
        subprocess.run(
            ["xcrun", "simctl", "launch", self.device, BUNDLE_ID, *self.arguments(save_failures)],
            check=True,
            capture_output=True,
        )

    def stop(self):
        subprocess.run(["xcrun", "simctl", "terminate", self.device, BUNDLE_ID], capture_output=True)


# reflex:end
# reflex:if android
def find_adb():
    """ADB, then adb on PATH, then platform-tools in ANDROID_HOME or the Android Studio default."""
    if "ADB" in os.environ:
        return os.environ["ADB"]
    if shutil.which("adb"):
        return shutil.which("adb")
    sdk = Path(os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT") or Path.home() / "Library/Android/sdk")
    return str(sdk / "platform-tools" / "adb")


class Emulator(Live):
    """The Android app on a running emulator, with the debug port forwarded to the Mac.

    ANDROID_SERIAL picks the device when more than one is attached.
    """

    activity = f"{BUNDLE_ID}/.MainActivity"

    def __init__(self):
        super().__init__("android")
        self.adb = find_adb()
        subprocess.run([self.adb, "forward", f"tcp:{self.port}", f"tcp:{self.port}"], check=True, capture_output=True)

    def start(self, save_failures):
        subprocess.run(
            [
                self.adb, "shell", "am", "start", "-W", "-n", self.activity,
                "--ez", "reflex_debug", "true",
                "--ez", "reflex_reset", "true",
                "--ei", "reflex_save_failures", str(save_failures),
            ],
            check=True,
            capture_output=True,
        )

    def stop(self):
        subprocess.run([self.adb, "shell", "am", "force-stop", BUNDLE_ID], capture_output=True)


# reflex:end
# reflex:if web
class Browser(Live):
    """The Web build in headless Chromium, with tools/web_host.py relaying its debug port."""

    http_port = 8734

    def __init__(self):
        super().__init__("web")
        self.relay = subprocess.Popen(
            [sys.executable, str(ROOT / "tools/web_host.py"), "--http-port", str(self.http_port)],
            stdout=subprocess.DEVNULL,
        )
        atexit.register(self.relay.terminate)
        time.sleep(0.5)
        if self.relay.poll() is not None:
            raise RuntimeError("web: tools/web_host.py exited; is another relay using its ports?")
        self.page = None

    def start(self, save_failures):
        url = f"http://127.0.0.1:{self.http_port}/?reflex-debug&reflex-reset&reflex-save-failures={save_failures}"
        self.page = subprocess.Popen(
            ["node", str(ROOT / "web/scripts/browser.mjs"), url],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
        )
        if self.page.stdout.readline().strip() != "ready":
            raise RuntimeError("web: the page did not render")

    def stop(self):
        if self.page is not None:
            self.page.stdin.close()
            self.page.wait(timeout=15)
            self.page.stdout.close()
            self.page = None


# reflex:end
def make_host(name):
    if name == "cli":
        return Headless()
    # reflex:if linux
    if name == "linux":
        return Process(name, built_product("desktop", "AppDesktop", "REFLEX_DESKTOP"))
    # reflex:end
    # reflex:if windows
    if name == "windows":
        return Process(name, built_product("desktop", "AppDesktop", "REFLEX_DESKTOP"))
    # reflex:end
    # reflex:if macos
    if name == "macos":
        default = ROOT / f"apple/build/Build/Products/Debug/{APP_NAME}.app/Contents/MacOS/{APP_NAME}"
        return Process(name, Path(os.environ.get("REFLEX_MACOS_APP", default)))
    # reflex:end
    # reflex:if ios
    if name == "ios":
        return Simulator()
    # reflex:end
    # reflex:if android
    if name == "android":
        return Emulator()
    # reflex:end
    # reflex:if web
    if name == "web":
        return Browser()
    # reflex:end
    raise ValueError(f"Unknown host {name}. Use cli or one of: {', '.join(LIVE_PORTS)}.")
