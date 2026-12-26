#!/usr/bin/env python3
"""Render the approved SVG with Inkscape and assemble platform icon resources.
Requires inkscape and ImageMagick. No Flutter dependencies are added.
"""
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/branding/cue_wave.svg"

def run(*args):
    subprocess.run([str(arg) for arg in args], check=True)

def render(source, destination, pixels, opaque=False):
    destination.parent.mkdir(parents=True, exist_ok=True)
    run("inkscape", source, "--export-type=png",
        f"--export-filename={destination}", f"--export-width={pixels}",
        f"--export-height={pixels}")
    if opaque:
        # App Store icon resources must have no alpha channel.
        run("magick", destination, "-background", "#202227", "-alpha", "remove",
            "-alpha", "off", "-depth", "8", f"PNG24:{destination}")

def main():
    with tempfile.TemporaryDirectory() as tmp:
        temp = Path(tmp)
        full = temp / "full.svg"
        full.write_text(SOURCE.read_text().replace(' rx="30"', ""), encoding="utf-8")
        # The selected C+wave sits within the maskable icon safe zone.
        render(SOURCE, ROOT / "assets/branding/cue_wave.png", 512)
        render(SOURCE, ROOT / "web/favicon.png", 32)
        for size in (192, 512):
            render(SOURCE, ROOT / f"web/icons/Icon-{size}.png", size)
            render(full, ROOT / f"web/icons/Icon-maskable-{size}.png", size, opaque=True)

        render(full, ROOT / "web/icons/apple-touch-icon.png", 180, opaque=True)
        for density, size in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                              ("xxhdpi", 144), ("xxxhdpi", 192)):
            render(full, ROOT / f"tools/android-icons/mipmap-{density}/ic_launcher.png",
                   size, opaque=True)

        ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
        for image in json.loads((ios / "Contents.json").read_text())["images"]:
            if "filename" in image:
                size = round(float(image["size"].split("x")[0]) * int(image["scale"][0]))
                render(full, ios / image["filename"], size, opaque=True)

        mac = ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
        for size in (16, 32, 64, 128, 256, 512, 1024):
            render(SOURCE, mac / f"app_icon_{size}.png", size)

        launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
        # Native launch image is 120 logical points, centered on charcoal.
        for scale in (1, 2, 3):
            suffix = "" if scale == 1 else f"@{scale}x"
            render(full, launch / f"LaunchImage{suffix}.png", 120 * scale, opaque=True)

        # ICO contains multiple true-color sizes for Windows shell and taskbar.
        pngs = []
        for size in (16, 24, 32, 48, 64, 128, 256):
            png = temp / f"icon-{size}.png"
            render(SOURCE, png, size)
            pngs.append(png)
        run("magick", *pngs, ROOT / "windows/runner/resources/app_icon.ico")

if __name__ == "__main__":
    main()
