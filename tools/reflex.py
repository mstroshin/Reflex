#!/usr/bin/env python3
import argparse
import json
import os
from pathlib import Path
import socket
import sys

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_FIXTURE = ROOT / "tests/fixtures/inventory.json"
HEADLESS = {
    "swift": ROOT / "ios/.build/debug/reflex-swift",
    "kotlin": ROOT / "android/cli/build/install/reflex-kotlin/bin/reflex-kotlin",
}
LIVE_PORTS = {"ios": 7331, "android": 7332}


def headless_command(target, fixture):
    binary = HEADLESS[target]
    if not binary.is_file():
        build = {
            "swift": "swift build --package-path ios",
            "kotlin": "./android/gradlew -p android -Pheadless :cli:installDist",
        }[target]
        raise FileNotFoundError(f"Build the {target} host first with {build}")
    return [str(binary), "--fixture", str(fixture)]


def request_live(port, line):
    with socket.create_connection(("127.0.0.1", port), timeout=5) as connection:
        connection.sendall(line.rstrip(b"\r\n") + b"\n")
        with connection.makefile("rb") as response:
            result = response.readline()
    if not result:
        raise ConnectionError(f"The debug host on port {port} closed without a reply")
    return result


def main():
    parser = argparse.ArgumentParser(description="Inspect and drive a Reflex host.")
    parser.add_argument("target", choices=[*HEADLESS, *LIVE_PORTS])
    parser.add_argument("--fixture", type=Path, help="Initial state for a headless session.")
    commands = parser.add_subparsers(dest="command")
    commands.add_parser("ls", help="Read the focused screen and its actions.")
    run = commands.add_parser("run", help="Dispatch an action and read the resulting screen.")
    run.add_argument("action")
    run.add_argument("input", nargs="?", help="Action input as a JSON object.")
    args = parser.parse_args()

    try:
        if args.target in HEADLESS:
            if args.command is not None:
                parser.error("Pipe NDJSON to a headless session to keep state between requests.")
            command = headless_command(args.target, args.fixture or DEFAULT_FIXTURE)
            os.execv(command[0], command)

        if args.fixture is not None:
            parser.error("--fixture is available for the headless hosts")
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
