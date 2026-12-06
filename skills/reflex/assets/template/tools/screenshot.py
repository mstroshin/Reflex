#!/usr/bin/env python3
"""Screenshots the desktop host on its two screens, driven over the debug socket.

CI runs it after the behavior tests and uploads the images.
"""
import argparse
from pathlib import Path
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tests.hosts import APP_NAME, make_host, port_answers, wait_until  # noqa: E402
from tools.reflex import request_live  # noqa: E402

HOSTS = [
    # reflex:if linux
    "linux",
    # reflex:end
    # reflex:if windows
    "windows",
    # reflex:end
]

# reflex:if windows
# The app window by its title; DWM gives its bounds without the invisible resize border.
# PowerShell passes $null to a string parameter as "", so FindWindow gets [NullString]::Value.
WINDOWS_WINDOW = r"""
param([string]$Path, [string]$Title)
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class ReflexWindow {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string type, string title);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out Rect rect, int size);
}
"@
$window = [ReflexWindow]::FindWindow([NullString]::Value, $Title)
if ($window -eq [IntPtr]::Zero) { exit 2 }
$rect = New-Object ReflexWindow+Rect
if ([ReflexWindow]::DwmGetWindowAttribute($window, 9, [ref]$rect, 16) -ne 0) { exit 3 }
$image = New-Object System.Drawing.Bitmap ($rect.Right - $rect.Left), ($rect.Bottom - $rect.Top)
[System.Drawing.Graphics]::FromImage($image).CopyFromScreen($rect.Left, $rect.Top, 0, 0, $image.Size)
$image.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
"""

WINDOWS_SCREEN = r"""
param([string]$Path, [string]$Title)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$image = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
[System.Drawing.Graphics]::FromImage($image).CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
$image.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
"""


def powershell(name, script, path):
    """A command that runs the script, saved next to the image, with the image path and window title."""
    file = path.with_name(f"{path.stem}-{name}.ps1")
    file.write_text(script, encoding="utf-8")
    return ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(file), str(path), APP_NAME]


# reflex:end
def commands(host, path):
    """Commands that capture the app window and, as a fallback, the whole screen."""
    # reflex:if windows
    if host == "windows":
        return powershell("window", WINDOWS_WINDOW, path), powershell("screen", WINDOWS_SCREEN, path)
    # reflex:end
    # reflex:if linux
    if host == "linux":
        return ["import", "-window", APP_NAME, str(path)], ["import", "-window", "root", str(path)]
    # reflex:end
    raise ValueError(host)


def succeeds(command):
    try:
        return subprocess.run(command, timeout=60).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def capture(host, path):
    """Captures the app window, or the whole screen if the window cannot be found."""
    time.sleep(1.5)  # let the toolkit draw the last change
    window, screen = commands(host, path)
    if succeeds(window):
        captured = True
    else:
        print(f"{host}: the app window was not found, capturing the whole screen", file=sys.stderr)
        captured = succeeds(screen)
    for script in path.parent.glob(f"{path.stem}-*.ps1"):
        script.unlink()
    if not captured:
        raise RuntimeError(f"{host}: could not capture {path}")
    print(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("host", choices=HOSTS)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    host = make_host(args.host)
    host.start(0)
    try:
        wait_until(lambda: port_answers(host.port), 60, "no debug socket")
        request_live(host.port, b'{"command":"run","action":"setDraft","input":{"text":"Buy milk"}}')
        capture(args.host, args.out / f"{args.host}-notes.png")
        request_live(host.port, b'{"command":"run","action":"openNote","input":{"id":"1"}}')
        capture(args.host, args.out / f"{args.host}-note.png")
    finally:
        host.stop()


if __name__ == "__main__":
    main()
