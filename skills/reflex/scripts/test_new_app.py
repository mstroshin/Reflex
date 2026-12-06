"""Tests for new_app.py: what each platform set produces, renaming and the platform markers.

  python3 -m unittest discover -s skills/reflex/scripts -v
"""
import importlib.util
import json
from pathlib import Path
import py_compile
import re
import socket
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parent / "new_app.py"
spec = importlib.util.spec_from_file_location("new_app", SCRIPT)
new_app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(new_app)

# Words that show a platform in an app's text: none of them may appear when the platform is left out.
PLATFORM_WORDS = {
    "ios": [r"\biOS\b", "UIKit", r"apple/iOS"],
    "macos": ["AppKit", r"apple/macOS", r"\bmacos\b"],
    "android": [r"(?i)android", "Compose", "Kotlin"],
    "windows": ["WinUI", r"\bWindows\b", r"\bwindows-latest\b", r"\"windows\""],
    "linux": ["GTK", r"\"linux\"", "xvfb"],
    "web": ["ElementaryUI", "web_host", r"\bWasm\b", r"\"web\""],
}
# Lines that may name a left-out platform: portable code in the Core and its CLI.
ALLOWED = [
    r"#if os\(Windows\)", r"#elseif os\(Windows\)", r"import ucrt", r"Glibc", r"Musl",
    r"platforms: \[\.iOS\(\.v26\), \.macOS\(\.v26\)\]",
    r"if os\.name == \"nt\"", r"EXE = ",
    r"On macOS|на macOS|На macOS|macOS-раннеры|sys\.platform == \"darwin\"|macOS Seatbelt",
    r"\.iOS\(", r"\.macOS\(", r"canImport\((AppKit|Gtk|WinUI)Backend\)", r"import (AppKit|Gtk|WinUI)Backend",
]


def generate(platforms, name="Mira", **options):
    directory = Path(tempfile.mkdtemp(prefix="reflex-new-app-"))
    destination = directory / name
    new_app.generate(name, options.pop("bundle_id", f"net.maxpax.{name.lower()}"), platforms, destination, **options)
    return destination


def text_files(root):
    for path in sorted(root.rglob("*")):
        if path.is_file() and path.suffix not in new_app.BINARY_SUFFIXES:
            yield path, path.read_text(encoding="utf-8")


class Markers(unittest.TestCase):
    def test_every_template_file_has_balanced_markers(self):
        for source, relative in new_app.template_files():
            if source.suffix in new_app.BINARY_SUFFIXES:
                continue
            text = source.read_text(encoding="utf-8")
            for chosen in (new_app.PLATFORMS, ["ios"], ["linux"], ["windows", "web"]):
                new_app.select_blocks(text, chosen, relative)

    def test_if_unless_and_nesting(self):
        text = "a\n# reflex:if ios linux\nb\n# reflex:if linux\nc\n# reflex:end\n# reflex:end\n# reflex:unless linux\nd\n# reflex:end\n"
        self.assertEqual(new_app.select_blocks(text, ["ios"], "t"), "a\n# reflex:if ios\nb\n# reflex:end\nd\n")
        self.assertEqual(
            new_app.select_blocks(text, ["linux"], "t"),
            "a\n# reflex:if linux\nb\n# reflex:if linux\nc\n# reflex:end\n# reflex:end\n",
        )
        self.assertEqual(new_app.select_blocks(text, ["web"], "t"), "a\nd\n")
        self.assertEqual(new_app.select_blocks(text, ["linux"], "t.md", keep_markers=False), "a\nb\nc\n")

    def test_broken_markers_are_rejected(self):
        for text in ("# reflex:if ios\n", "# reflex:end\n", "# reflex:if tvos\n# reflex:end\n"):
            with self.subTest(text=text), self.assertRaises(new_app.GeneratorError):
                new_app.select_blocks(text, ["ios"], "t")


class Generate(unittest.TestCase):
    def test_all_platforms(self):
        app = generate(new_app.PLATFORMS, team="ABCDE12345")
        for path in ("apple/iOS", "apple/macOS", "android/app/src/main/kotlin/net/maxpax/mira", "desktop", "web",
                     "tools/web_host.py", "tools/screenshot.py", "AGENTS.md", "CLAUDE.md", ".gitignore",
                     ".github/workflows/ci.yml"):
            with self.subTest(path=path):
                self.assertTrue((app / path).exists())
        reflex = (app / "tools/reflex.py").read_text(encoding="utf-8")
        self.assertIn('"windows": 7336', reflex)
        self.assertIn("DEVELOPMENT_TEAM: ABCDE12345", (app / "apple/project.yml").read_text(encoding="utf-8"))
        ci = (app / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        self.assertIn("name: Linux · Core, CLI and GTK 4", ci)
        self.assertNotIn("name: Linux · Core and CLI", ci)
        self.assertIn("windows:", ci)
        self.check_common(app, "Mira", "net.maxpax.mira")

    def test_apple_only(self):
        app = generate(["ios", "macos"])
        self.check_only(app, {"ios", "macos"})
        self.assertEqual(sorted(path.name for path in (app / "tools").iterdir()), ["reflex.py"])

    def test_each_platform_alone(self):
        for platform in new_app.PLATFORMS:
            with self.subTest(platform=platform):
                app = generate([platform], name="Solo")
                self.check_only(app, {platform})
                self.check_common(app, "Solo", "net.maxpax.solo")

    def test_port_base_and_bundle_id(self):
        app = generate(["web", "linux"], name="Second", bundle_id="dev.example.second_app", port_base=7431)
        reflex = (app / "tools/reflex.py").read_text(encoding="utf-8")
        self.assertIn('"web": 7434', reflex)
        self.assertIn('"linux": 7435', reflex)
        self.assertIn("http_port = 8834", (app / "tests/hosts.py").read_text(encoding="utf-8"))
        self.assertIn("7434", (app / "web/Sources/AppWeb/DebugBridge.swift").read_text(encoding="utf-8"))
        self.assertIn('BUNDLE_ID = "dev.example.second_app"', (app / "tests/hosts.py").read_text(encoding="utf-8"))
        self.assertIn('"second.notes"', (app / "web/Sources/AppWeb/BrowserNoteStore.swift").read_text(encoding="utf-8"))

    def test_bundle_id_that_contains_the_template_name(self):
        app = generate(["android"], name="Starter2", bundle_id="net.maxpax.starter2")
        self.assertTrue((app / "android/app/src/main/kotlin/net/maxpax/starter2/MainActivity.kt").exists())
        gradle = (app / "android/app/build.gradle.kts").read_text(encoding="utf-8")
        self.assertIn('applicationId = "net.maxpax.starter2"', gradle)

    def test_busy_ports(self):
        self.assertEqual(new_app.app_ports(["ios", "web"], 7431), {"ios": 7431, "web": 7434, "web page": 8834})
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            listener.listen()
            port = listener.getsockname()[1]
            base = port - new_app.PORT_OFFSETS["macos"]
            self.assertEqual(new_app.busy_ports(["macos"], base), {"macos": port})
            self.assertNotEqual(new_app.free_port_base(["macos"]), base)
            destination = Path(tempfile.mkdtemp(prefix="reflex-new-app-")) / "Busy"
            arguments = ["Busy", "--platforms", "macos", "--port-base", str(base), "--dest", str(destination), "--no-git"]
            self.assertEqual(new_app.main(arguments), 2)
            self.assertFalse(destination.exists())
        self.assertNotEqual(new_app.free_port_base(["ios"], "Mira"), new_app.free_port_base(["ios"], "Quill"))

    def test_invalid_input(self):
        for name, bundle_id in (("mira", "net.maxpax.mira"), ("Mira App", "net.maxpax.mira"),
                                ("Mira", "mira"), ("Mira", "net.maxpax.new"), ("Mira", "net.max-pax.mira"),
                                ("Mira", "net.Maxpax.mira")):
            with self.subTest(name=name, bundle_id=bundle_id), self.assertRaises(new_app.GeneratorError):
                new_app.generate(name, bundle_id, ["ios"], Path(tempfile.mkdtemp()) / "x")
        with self.assertRaises(new_app.GeneratorError):
            new_app.parse_platforms("ios,tvos")
        self.assertEqual(new_app.parse_platforms("web, ios"), ["ios", "web"])

    def test_existing_folder_is_not_overwritten(self):
        app = generate(["ios"])
        with self.assertRaises(new_app.GeneratorError):
            new_app.generate("Mira", "net.maxpax.mira", ["ios"], app)

    def check_common(self, app, name, bundle_id):
        for path, text in text_files(app):
            relative = path.relative_to(app).as_posix()
            with self.subTest(file=relative):
                self.assertNotIn("Starter", text)
                self.assertNotIn("net.maxpax.starter", text)
                self.assertIsNone(re.search(r"\bstarter\b", text))
                if path.suffix == ".py":
                    py_compile.compile(str(path), doraise=True)
                if path.suffix == ".json" and "expected" in relative:
                    json.loads(text)
                if path.suffix == ".md":
                    self.assertNotIn("reflex:", text)
        self.assertIn(name, (app / "README.md").read_text(encoding="utf-8"))
        hosts = (app / "tests/hosts.py").read_text(encoding="utf-8")
        self.assertIn(f'BUNDLE_ID = "{bundle_id}"', hosts)

    def check_only(self, app, chosen):
        reflex = (app / "tools/reflex.py").read_text(encoding="utf-8")
        ports = re.findall(r'^\s+"(\w+)": \d+,$', reflex, re.M)
        self.assertEqual(set(ports), chosen)
        self.assertEqual((app / "apple").exists(), bool(chosen & {"ios", "macos"}))
        self.assertEqual((app / "android").exists(), "android" in chosen)
        self.assertEqual((app / "desktop").exists(), bool(chosen & {"linux", "windows"}))
        self.assertEqual((app / "web").exists(), "web" in chosen)
        ci = (app / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        self.assertEqual("windows:" in ci, "windows" in chosen)
        self.assertEqual("GTK" in ci, "linux" in chosen)
        self.assertEqual(ci.count("    name: Linux"), 1)
        # Shared host folders: none of their paths may stay without a platform that uses them.
        for folder, users in (("desktop/", {"linux", "windows"}), ("apple/", {"ios", "macos"})):
            if not chosen & users:
                for path, text in text_files(app):
                    # A path in the app, not a GitHub URL such as github.com/apple/swift-log in a lock file.
                    if re.search(rf"(?<![\w/.]){folder}", text):
                        self.fail(f"{sorted(chosen)}: {path.relative_to(app)} names {folder}")
        for platform in set(new_app.PLATFORMS) - chosen:
            for path, text in text_files(app):
                if path.name in ("package-lock.json", "Package.resolved", "gradlew", "gradlew.bat"):
                    continue  # lock files and the Gradle wrapper are written for every OS
                for number, line in enumerate(text.splitlines(), start=1):
                    if any(re.search(allowed, line) for allowed in ALLOWED):
                        continue
                    for word in PLATFORM_WORDS[platform]:
                        if re.search(word, line):
                            self.fail(f"{sorted(chosen)}: {path.relative_to(app)}:{number} names {platform}: {line.strip()}")


if __name__ == "__main__":
    unittest.main()
