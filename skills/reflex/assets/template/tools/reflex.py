#!/usr/bin/env python3
"""Inspect and drive the app: the headless CLI or a running Debug build's introspection socket.

  tools/reflex.py cli                      NDJSON session on stdin and stdout, state kept to the end
  tools/reflex.py <host> ls                the focused screen, its state and actions
  tools/reflex.py <host> run ACTION [JSON] run an action and print the new screen
"""
import argparse
import json
import os
from pathlib import Path
import socket
import sys

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_FIXTURE = ROOT / "tests/fixtures/notes.json"
EXE = ".exe" if os.name == "nt" else ""
HEADLESS = "cli"
# Each live host's Debug build listens on 127.0.0.1 at its own port.
LIVE_PORTS = {
    # reflex:if ios
    "ios": 7331,
    # reflex:end
    # reflex:if android
    "android": 7332,
    # reflex:end
    # reflex:if macos
    "macos": 7333,
    # reflex:end
    # reflex:if web
    "web": 7334,
    # reflex:end
    # reflex:if linux
    "linux": 7335,
    # reflex:end
    # reflex:if windows
    "windows": 7336,
    # reflex:end
}
# The hosts that run on a Mac: REFLEX_HOSTS=local tests all of them.
# reflex:if linux
# The Linux host runs there with GTK from Homebrew.
# reflex:end
LOCAL_HOSTS = [
    HEADLESS,
    # reflex:if ios
    "ios",
    # reflex:end
    # reflex:if macos
    "macos",
    # reflex:end
    # reflex:if android
    "android",
    # reflex:end
    # reflex:if web
    "web",
    # reflex:end
    # reflex:if linux
    "linux",
    # reflex:end
]


def built_product(package, product, variable):
    """Path to a debug build of a SwiftPM product, unless the environment variable names one."""
    if variable in os.environ:
        return Path(os.environ[variable])
    build = ROOT / package / ".build"
    patterns = [f"debug/{product}{EXE}", f"*/debug/{product}{EXE}", f"out/Products/Debug*/{product}{EXE}"]
    found = [path for pattern in patterns for path in build.glob(pattern) if path.is_file()]
    if not found:
        raise FileNotFoundError(f"Build {product} first with: swift build --package-path {package}")
    return max(found, key=lambda path: path.stat().st_mtime)


def headless_command(fixture):
    return [str(built_product("core", "reflex-cli", "REFLEX_CLI")), "--fixture", str(fixture)]


def request_live(port, line, timeout=5):
    with socket.create_connection(("127.0.0.1", port), timeout=timeout) as connection:
        connection.sendall(line.rstrip(b"\r\n") + b"\n")
        with connection.makefile("rb") as response:
            result = response.readline()
    if not result:
        raise ConnectionError(f"The debug host on port {port} closed without a reply")
    return result


def main():
    parser = argparse.ArgumentParser(description="Inspect and drive the app through introspection.")
    parser.add_argument("target", choices=[HEADLESS, *LIVE_PORTS])
    parser.add_argument("--fixture", type=Path, help="Initial state for a headless session.")
    commands = parser.add_subparsers(dest="command")
    commands.add_parser("ls", help="Read the focused screen and its actions.")
    run = commands.add_parser("run", help="Dispatch an action and read the resulting screen.")
    run.add_argument("action")
    run.add_argument("input", nargs="?", help="Action input as a JSON object.")
    args = parser.parse_args()

    try:
        if args.target == HEADLESS:
            if args.command is not None:
                parser.error("Pipe NDJSON to a headless session to keep state between requests.")
            command = headless_command(args.fixture or DEFAULT_FIXTURE)
            if os.name == "nt":
                import subprocess
                return subprocess.call(command)
            os.execv(command[0], command)

        if args.fixture is not None:
            parser.error("--fixture is available for the headless host")
        port = LIVE_PORTS[args.target]
        if args.command is None:
            for line in sys.stdin.buffer:
                sys.stdout.buffer.write(request_live(port, line))
                sys.stdout.buffer.flush()
            return 0

        request = {"command": args.command}
        if args.command == "run":
            request["action"] = args.action
            if args.input is not None:
                request["input"] = json.loads(args.input)
        result = json.loads(request_live(port, json.dumps(request).encode("utf-8")))
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["ok"] else 1
    except (OSError, ValueError) as error:
        print(f"reflex: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
