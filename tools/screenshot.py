#!/usr/bin/env python3
"""Screenshots the Linux or Windows host on its list and detail screens, driven over the debug socket.

CI runs it on a virtual display (Linux) or the runner's desktop (Windows) and uploads the images.
"""
import argparse
from pathlib import Path
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests.hosts import make_host, port_answers, wait_until  # noqa: E402
from tools.reflex import request_live  # noqa: E402

WINDOWS_CAPTURE = """
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$image = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
[System.Drawing.Graphics]::FromImage($image).CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
$image.Save($args[0], [System.Drawing.Imaging.ImageFormat]::Png)
"""


def capture(host, path):
    time.sleep(1.5)  # let the toolkit draw the last change
    if host == "windows":
        command = ["powershell", "-NoProfile", "-Command", f"& {{{WINDOWS_CAPTURE}}} '{path}'"]
    else:
        command = ["import", "-window", "root", str(path)]
    subprocess.run(command, check=True)
    print(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("host", choices=["linux", "windows"])
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    host = make_host(args.host)
    host.start(0)
    try:
        wait_until(lambda: port_answers(host.port), 60, "no debug socket")
        capture(args.host, args.out / f"{args.host}-list.png")
        for request in (
            b'{"command":"run","action":"openProduct","input":{"id":"usb-c-cable"}}',
            b'{"command":"run","action":"increment"}',
        ):
            request_live(host.port, request)
        capture(args.host, args.out / f"{args.host}-detail.png")
    finally:
        host.stop()


if __name__ == "__main__":
    main()
