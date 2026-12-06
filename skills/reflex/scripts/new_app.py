#!/usr/bin/env python3
"""Creates a new app on the Reflex architecture from the template in ../assets/template.

  python3 new_app.py Mira
  python3 new_app.py Mira --platforms ios,macos,android --bundle-id net.maxpax.mira --dest ~/Workspace/Apps/Mira

The app gets a Swift Core with introspection, the headless CLI, behavior tests, a native host for each
chosen platform, CI for the chosen platforms that run on GitHub (Linux and Windows; the Core and CLI
always), a README, AGENTS.md and a git repository with the first commit.
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import zlib

TEMPLATE = Path(__file__).resolve().parents[1] / "assets" / "template"
PLATFORMS = ["ios", "macos", "android", "windows", "linux", "web"]
DEFAULT_PORT_BASE = 7331
# The template app is called Starter with this bundle ID; ports are offsets from DEFAULT_PORT_BASE.
TEMPLATE_NAME = "Starter"
TEMPLATE_BUNDLE_ID = "net.maxpax.starter"
TEMPLATE_PORTS = ["7331", "7332", "7333", "7334", "7335", "7336", "8734"]
TEMPLATE_TEAM = 'DEVELOPMENT_TEAM: ""'
# Each platform's debug port as an offset from the base; Web also serves its page on 8734 + offset.
PORT_OFFSETS = {"ios": 0, "android": 1, "macos": 2, "web": 3, "linux": 4, "windows": 5}
WEB_HTTP_PORT = 8734

# Which platforms need a path. The first matching prefix wins; other paths are always copied.
PATH_PLATFORMS = [
    ("apple/iOS/", {"ios"}),
    ("apple/macOS/", {"macos"}),
    ("apple/", {"ios", "macos"}),
    ("android/", {"android"}),
    ("desktop/", {"linux", "windows"}),
    ("web/", {"web"}),
    ("tools/web_host.py", {"web"}),
    ("tools/screenshot.py", {"linux", "windows"}),
]
# Build output and local state that never belong in a new app.
SKIP_NAMES = {
    ".build", ".build-debug", ".gradle", ".kotlin", "build", "dist", "dist-debug", "node_modules",
    "DerivedData", "xcuserdata", "__pycache__", ".DS_Store", "local.properties", ".swiftpm",
}
SKIP_SUFFIXES = (".xcodeproj", ".pyc")
BINARY_SUFFIXES = (".jar", ".png", ".jpg", ".ico", ".icns", ".webp")
EXECUTABLES = {"android/gradlew", "tools/reflex.py", "tools/web_host.py", "tools/screenshot.py"}

MARKER = re.compile(r"^\s*(?:#|//|<!--)\s*reflex:(if|unless|end)\b([a-z ]*?)\s*(?:-->)?\s*$")
NAME = re.compile(r"^[A-Z][A-Za-z0-9]{0,39}$")
BUNDLE_SEGMENT = re.compile(r"^[a-z][a-z0-9_]*$")
# Bundle ID segments become Kotlin and Java package names on Android.
KEYWORDS = {
    "abstract", "as", "assert", "boolean", "break", "byte", "case", "catch", "char", "class", "const",
    "continue", "default", "do", "double", "else", "enum", "extends", "false", "final", "finally", "float",
    "for", "fun", "goto", "if", "implements", "import", "in", "instanceof", "int", "interface", "is", "long",
    "native", "new", "null", "object", "package", "private", "protected", "public", "return", "short",
    "static", "strictfp", "super", "switch", "synchronized", "this", "throw", "throws", "transient", "true",
    "try", "typealias", "typeof", "val", "var", "void", "volatile", "when", "while",
}


class GeneratorError(Exception):
    pass


def parse_platforms(text):
    if text.strip() == "all":
        return list(PLATFORMS)
    chosen = [item.strip().lower() for item in text.split(",") if item.strip()]
    unknown = [item for item in chosen if item not in PLATFORMS]
    if unknown:
        raise GeneratorError(f"Unknown platform {', '.join(unknown)}. Choose from: {', '.join(PLATFORMS)}, or all.")
    if not chosen:
        raise GeneratorError("Choose at least one platform; the headless CLI is always included.")
    return [platform for platform in PLATFORMS if platform in chosen]


def check_name(name):
    if not NAME.match(name):
        raise GeneratorError(
            f"The name {name!r} must start with a capital letter and use only Latin letters and digits, "
            "up to 40 characters, like Mira or NotesPro."
        )


def check_bundle_id(bundle_id):
    segments = bundle_id.split(".")
    if len(segments) < 2 or not all(BUNDLE_SEGMENT.match(segment) for segment in segments):
        raise GeneratorError(
            f"The bundle ID {bundle_id!r} must have two or more dot-separated parts of lowercase Latin letters, "
            "digits and underscores, each starting with a letter, like net.maxpax.mira. Android uses it as a package name."
        )
    reserved = [segment for segment in segments if segment in KEYWORDS]
    if reserved:
        raise GeneratorError(f"The bundle ID part {reserved[0]!r} is a Kotlin or Java keyword; Android cannot use it in a package name.")


def platforms_for(relative):
    for prefix, platforms in PATH_PLATFORMS:
        if relative == prefix or relative.startswith(prefix):
            return platforms
    return None


def select_blocks(text, chosen, origin, keep_markers=True):
    """Keeps the reflex:if blocks for the chosen platforms and drops the others.

    A block starts with a comment line `reflex:if ios macos` (kept when any of them is chosen) or
    `reflex:unless linux` (kept when none of them is chosen) and ends with `reflex:end`. Kept `if`
    markers stay in the app with only the chosen platforms, so a later change can find each
    platform's code; `unless` markers are dropped. Markdown drops every marker: a comment line
    would end a table.
    """
    output = []
    stack = []  # for each open block: is it kept?
    for number, line in enumerate(text.splitlines(keepends=True), start=1):
        match = MARKER.match(line.rstrip("\r\n"))
        if match is None:
            if all(kept for kept, _ in stack):
                output.append(line)
            continue
        kind, argument = match.group(1), match.group(2).split()
        if kind == "end":
            if not stack:
                raise GeneratorError(f"{origin}:{number}: reflex:end without reflex:if")
            kept, show = stack.pop()
            if all(open_kept for open_kept, _ in stack) and kept and show:
                output.append(line)
            continue
        unknown = [item for item in argument if item not in PLATFORMS]
        if not argument or unknown:
            raise GeneratorError(f"{origin}:{number}: reflex:{kind} needs platforms from {', '.join(PLATFORMS)}")
        selected = [platform for platform in argument if platform in chosen]
        kept = bool(selected) if kind == "if" else not selected
        show = kind == "if" and keep_markers
        if all(open_kept for open_kept, _ in stack) and kept and show:
            output.append(line.replace(" ".join(argument), " ".join(selected), 1))
        stack.append((kept, show))
    if stack:
        raise GeneratorError(f"{origin}: reflex:if or reflex:unless without reflex:end")
    return "".join(output)


def substitutions(name, bundle_id, port_base, team):
    """Replaces the template's identity with the new app's in one pass, so no replacement is replaced again."""
    pairs = {
        TEMPLATE_BUNDLE_ID: bundle_id,
        TEMPLATE_BUNDLE_ID.replace(".", "/"): bundle_id.replace(".", "/"),
        TEMPLATE_NAME: name,
        TEMPLATE_NAME.lower(): name.lower(),
    }
    if team:
        pairs[TEMPLATE_TEAM] = f"DEVELOPMENT_TEAM: {team}"
    offset = port_base - DEFAULT_PORT_BASE
    if offset:
        pairs.update({port: str(int(port) + offset) for port in TEMPLATE_PORTS})
    tokens = sorted(pairs, key=len, reverse=True)
    pattern = re.compile("|".join(rf"\b{re.escape(token)}\b" if token.isdigit() else re.escape(token) for token in tokens))
    return lambda text: pattern.sub(lambda match: pairs[match.group(0)], text)


def template_files():
    for path in sorted(TEMPLATE.rglob("*")):
        relative = path.relative_to(TEMPLATE)
        if any(part in SKIP_NAMES or part.endswith(SKIP_SUFFIXES) for part in relative.parts):
            continue
        if path.is_file():
            yield path, relative.as_posix()


def generate(name, bundle_id, chosen, destination, port_base=DEFAULT_PORT_BASE, team=None):
    """Writes the app into `destination`, which must not exist or be empty. Returns the written paths."""
    check_name(name)
    check_bundle_id(bundle_id)
    if not 1024 <= port_base <= 65535 - 1403:
        raise GeneratorError("The port base must leave room for seven ports: use 1024–64132.")
    if destination.exists() and any(destination.iterdir()):
        raise GeneratorError(f"{destination} already exists and is not empty.")
    if not TEMPLATE.is_dir():
        raise GeneratorError(f"The template is missing: {TEMPLATE}")

    rename = substitutions(name, bundle_id, port_base, team)
    written = []
    for source, relative in template_files():
        needed = platforms_for(relative)
        if needed is not None and not needed & set(chosen):
            continue
        target_relative = rename(relative)
        target = destination / target_relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.suffix in BINARY_SUFFIXES:
            shutil.copyfile(source, target)
        else:
            with open(source, encoding="utf-8", newline="") as file:
                text = file.read()
            text = select_blocks(text, chosen, relative, keep_markers=not relative.endswith(".md"))
            text = rename(text)
            with open(target, "w", encoding="utf-8", newline="") as file:
                file.write(text)
        if relative in EXECUTABLES:
            target.chmod(target.stat().st_mode | 0o111)
        written.append(target_relative)
    return written


def detect_team():
    """The team of the only Apple Development certificate in the keychain, if there is exactly one."""
    if sys.platform != "darwin" or not shutil.which("security"):
        return None
    try:
        pem = subprocess.run(
            ["security", "find-certificate", "-a", "-c", "Apple Development", "-p"],
            capture_output=True, text=True, timeout=10,
        ).stdout
        teams = set()
        for block in re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", pem, re.S):
            subject = subprocess.run(
                ["openssl", "x509", "-noout", "-subject"], input=block, capture_output=True, text=True, timeout=10,
            ).stdout
            teams.update(re.findall(r"OU\s*=\s*([A-Z0-9]{10})", subject))
        return teams.pop() if len(teams) == 1 else None
    except (OSError, subprocess.SubprocessError):
        return None


def app_ports(chosen, port_base):
    """The loopback ports the app's Debug builds and tests use, by name."""
    offset = port_base - DEFAULT_PORT_BASE
    ports = {platform: port_base + PORT_OFFSETS[platform] for platform in chosen}
    if "web" in chosen:
        ports["web page"] = WEB_HTTP_PORT + offset
    return ports


def port_in_use(port):
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.2):
            return True
    except OSError:
        return False


def busy_ports(chosen, port_base):
    return {name: port for name, port in app_ports(chosen, port_base).items() if port_in_use(port)}


def free_port_base(chosen, name=""):
    """A base, in steps of 100 from 7331, whose ports nothing on this Mac answers. The search starts
    at a place picked by the app name, so two apps created at the same time get different bases.
    Bases stay within 1400 of 7331: there an app's debug ports never meet another app's Web page port
    (8734 + offset)."""
    bases = list(range(DEFAULT_PORT_BASE, DEFAULT_PORT_BASE + 1400, 100))
    start = zlib.crc32(name.encode()) % len(bases) if name else 0
    for base in bases[start:] + bases[:start]:
        if not busy_ports(chosen, base):
            return base
    return None


def run_step(command, cwd, description):
    try:
        result = subprocess.run(command, cwd=cwd, capture_output=True, text=True)
    except OSError as error:
        print(f"warning: {description} failed: {error}", file=sys.stderr)
        return False
    if result.returncode != 0:
        print(f"warning: {description} failed:\n{result.stderr.strip() or result.stdout.strip()}", file=sys.stderr)
        return False
    return True


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Create a new app on the Reflex architecture: Swift Core, introspection, headless CLI, "
        "behavior tests, CI and a native host for each chosen platform.",
    )
    parser.add_argument("name", help="App name in PascalCase, such as Mira. Used for the folder, Xcode project and window titles.")
    parser.add_argument("--platforms", default="all", help=f"Comma-separated: {','.join(PLATFORMS)}, or all (default). The CLI is always included.")
    parser.add_argument("--bundle-id", help="Bundle ID and Android application ID. Default: net.maxpax.<name in lowercase>.")
    parser.add_argument("--dest", type=Path, help="Folder for the app. Default: ~/Workspace/Apps/<Name>.")
    parser.add_argument("--port-base", type=int, default=DEFAULT_PORT_BASE,
                        help="First debug port: ios, android, macos, web, linux, windows take this and the next five. "
                        f"Default {DEFAULT_PORT_BASE}. Pick another base for apps that run side by side.")
    parser.add_argument("--team", help="Apple development team ID for signing. Default: the team of your only Apple Development certificate.")
    parser.add_argument("--no-git", action="store_true", help="Do not create a git repository.")
    parser.add_argument("--allow-busy-ports", action="store_true",
                        help="Create the app even if something on this Mac already answers on its ports.")
    args = parser.parse_args(argv)

    try:
        chosen = parse_platforms(args.platforms)
        check_name(args.name)
        bundle_id = args.bundle_id or f"net.maxpax.{args.name.lower()}"
        destination = (args.dest or Path.home() / "Workspace" / "Apps" / args.name).expanduser().resolve()
        apple = bool({"ios", "macos"} & set(chosen))
        busy = busy_ports(chosen, args.port_base)
        if busy and not args.allow_busy_ports:
            listed = ", ".join(f"{port} ({name})" for name, port in busy.items())
            suggestion = free_port_base(chosen, args.name)
            raise GeneratorError(
                f"Something on this Mac already answers on {listed}; the behavior tests would talk to it instead of "
                f"this app. Use --port-base {suggestion}, whose ports are free now, or stop that app."
                if suggestion else f"Something on this Mac already answers on {listed}. Stop it or pick another --port-base."
            )
        team = args.team or (detect_team() if apple else None)
        written = generate(args.name, bundle_id, chosen, destination, args.port_base, team)
    except GeneratorError as error:
        print(f"new_app: {error}", file=sys.stderr)
        return 2

    print(f"Created {args.name} ({bundle_id}) in {destination}: {len(written)} files")
    print(f"Platforms: {', '.join(chosen)} and the headless CLI")
    if apple:
        if not team:
            print("warning: no Apple team found; set DEVELOPMENT_TEAM in apple/project.yml to run on a device", file=sys.stderr)
        if shutil.which("xcodegen"):
            if run_step(["xcodegen", "--quiet"], destination / "apple", "xcodegen"):
                print(f"Generated apple/{args.name}.xcodeproj")
        else:
            print("warning: xcodegen is not installed (brew install xcodegen); run it in apple/ to create the Xcode project", file=sys.stderr)
    if not args.no_git:
        if run_step(["git", "init", "-q", "-b", "main"], destination, "git init"):
            run_step(["git", "add", "-A"], destination, "git add")
            if run_step(["git", "commit", "-q", "-m", f"Create {args.name} from the Reflex template"], destination, "git commit"):
                print("Created a git repository with the first commit on main")
    print(f"Next: cd {destination} && swift build --package-path core && python3 -m unittest tests.test_behavior")
    print("The README lists the build and test commands for each platform.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
