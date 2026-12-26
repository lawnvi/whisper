#!/usr/bin/env python3
"""Builds the app icon of every platform from app_icon/. Run it by hand on a Mac
with Xcode 26 or later and Pillow after changing the icon, and commit the output.

app_icon/AppIcon.icon is the icon and opens in Icon Composer. Small.icon is the
ring alone, for bitmaps of up to 60 px, where the word is a smudge.

macOS gets the compiled icon (Assets.car, and an .icns for older systems) as
plain resources instead of the document: releases are built with an Xcode that
cannot compile .icon files. The other platforms have no glass of their own, so
they get bitmaps with Apple's rendering in them. The product site, a repository
of its own in whisper-web/, gets its icons too when it is there: commit those
in that repository.
"""

import io
import json
import shutil
import struct
import subprocess
import tempfile
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageChops, ImageCms, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "app_icon"
MACOS = ROOT / "macos/Runner/AppIcon"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
ANDROID = ROOT / "android/app/src/main"
WEB = ROOT / "whisper-web"

MASTER = 1024
RING_ONLY_UP_TO = 60
FAVICON_SIZES = (16, 32, 48, 256)
ICO_SIZES = (16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 128, 256)
MIPMAPS = {"ldpi": 36, "mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
# The Windows plate has no margin around it, so the ring sits further in.
WINDOWS_ART = 0.9
# Plate gradient of icon.json, for the square bitmaps.
PLATE_TOP, PLATE_BOTTOM = (255, 255, 255), (237, 244, 250)


def run(*command):
    result = subprocess.run([str(c) for c in command], capture_output=True, text=True)
    if result.returncode:
        raise SystemExit(f"{command[0]} failed:\n{result.stdout}{result.stderr}")
    return result.stdout.strip()


def ictool():
    developer = Path(run("xcode-select", "-p"))
    return developer.parent / "Applications/Icon Composer.app/Contents/Executables/ictool"


@lru_cache(maxsize=None)
def master(name, art=1.0, rendition="Default"):
    """The rounded plate, edge to edge, in sRGB. ictool exports Display P3."""
    with tempfile.TemporaryDirectory() as temp:
        document = Path(temp) / "Icon.icon"
        shutil.copytree(SOURCE / f"{name}.icon", document)
        if art != 1.0:
            path = document / "icon.json"
            icon = json.loads(path.read_text())
            for group in icon["groups"]:
                group["position"] = {"scale": art, "translation-in-points": [0, 0]}
            path.write_text(json.dumps(icon))
        output = Path(temp) / "icon.png"
        run(ictool(), document, "--export-image", "--output-file", output,
            "--platform", "macOS", "--rendition", rendition,
            "--width", MASTER, "--height", MASTER, "--scale", 1)
        image = Image.open(output)
        profile = ImageCms.ImageCmsProfile(io.BytesIO(image.info["icc_profile"]))
        image = image.convert("RGBA")
    rgb = ImageCms.profileToProfile(
        image.convert("RGB"), profile, ImageCms.createProfile("sRGB"), outputMode="RGB")
    rgb.putalpha(image.getchannel("A"))
    return rgb


def source_for(size, art=1.0, rendition="Default"):
    return master("Small" if size <= RING_ONLY_UP_TO else "AppIcon", art, rendition)


def shrink(image, size):
    return image.resize((size, size), Image.LANCZOS)


def plate(size, art=1.0, rendition="Default"):
    """The plate with a one-pixel grey edge: only Apple's systems draw a shadow,
    and without either it disappears on white."""
    image = source_for(size, art, rendition).copy()
    alpha = image.getchannel("A")
    edge = max(1, round(MASTER / size))
    inner = Image.new("L", image.size, 0)
    inner.paste(shrink(alpha, MASTER - 2 * edge), (edge, edge))
    line = ImageChops.subtract(alpha, inner).point(lambda v: round(v * 0.14))
    image.paste(Image.new("RGB", image.size, 0), (0, 0), line)
    image.putalpha(alpha)
    return shrink(image, size)


def square(size):
    """Opaque and without the plate's own corners and edge light: iOS cuts the
    shape itself, and the App Store refuses alpha."""
    image = source_for(size)
    column = Image.new("RGB", (1, MASTER))
    for y in range(MASTER):
        t = y / (MASTER - 1)
        column.putpixel((0, y), tuple(
            round(a + (b - a) * t) for a, b in zip(PLATE_TOP, PLATE_BOTTOM)))
    base = column.resize((MASTER, MASTER))
    base.paste(image.convert("RGB"), (0, 0), disc_mask(480, feather=7))
    return shrink(base, size)


def disc_mask(radius, feather=0):
    mask = Image.new("L", (MASTER, MASTER), 0)
    centre = MASTER / 2
    ImageDraw.Draw(mask).ellipse(
        (centre - radius, centre - radius, centre + radius, centre + radius), fill=255)
    return mask.filter(ImageFilter.GaussianBlur(feather)) if feather else mask


def round_icon(size):
    """The plate cut to a circle."""
    image = square(MASTER).convert("RGBA")
    image.putalpha(disc_mask(MASTER / 2 - 2))
    return shrink(image, size)


def dib(image):
    """A 32-bit .ico entry: header, BGRA rows from the bottom, empty mask."""
    size = image.width
    header = struct.pack("<IiiHHIIiiII", 40, size, size * 2, 1, 32, 0, 0, 0, 0, 0, 0)
    pixels = image.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
    return header + pixels + bytes((size + 31) // 32 * 4 * size)


def png(image):
    out = io.BytesIO()
    # The sRGB profile Pillow attaches holds the time it was made, so every run
    # would change every file.
    image.save(out, "PNG", optimize=True, icc_profile=None)
    return out.getvalue()


def ico(sizes, art):
    """Bitmaps up to 128 px and PNG above, which every reader of .ico takes."""
    bodies = [png(plate(s, art)) if s > 128 else dib(plate(s, art)) for s in sizes]
    offset = 6 + 16 * len(sizes)
    directory = struct.pack("<HHH", 0, 1, len(sizes))
    for size, body in zip(sizes, bodies):
        directory += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(body), offset)
        offset += len(body)
    return directory + b"".join(bodies)


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    print(path.relative_to(ROOT))


def build_macos():
    with tempfile.TemporaryDirectory() as temp:
        run("xcrun", "actool", "--compile", temp, "--app-icon", "AppIcon",
            "--platform", "macosx", "--minimum-deployment-target", "10.15",
            "--output-partial-info-plist", Path(temp) / "partial.plist",
            SOURCE / "AppIcon.icon")
        for name in ("Assets.car", "AppIcon.icns"):
            write(MACOS / name, (Path(temp) / name).read_bytes())


def build_web():
    write(WEB / "app/favicon.ico", ico(FAVICON_SIZES, 1.0))
    write(WEB / "public/icon.png", png(plate(32)))
    write(WEB / "public/apple-icon.png", png(square(180)))
    for size in (192, 512):
        write(WEB / f"public/android-chrome-{size}x{size}.png", png(plate(size)))
    # The page's last scene closes its ring into the icon, in the page's theme.
    for name, rendition in (("light", "Default"), ("dark", "Dark")):
        out = io.BytesIO()
        plate(640, rendition=rendition).save(out, "WEBP", quality=92, method=6, icc_profile=None)
        write(WEB / f"public/app-icon-{name}.webp", out.getvalue())


def main():
    build_macos()
    for entry in json.loads((IOS / "Contents.json").read_text())["images"]:
        points = float(entry["size"].split("x")[0])
        scale = int(entry.get("scale", "1x")[0])
        write(IOS / entry["filename"], png(square(round(points * scale))))
    write(ANDROID / "ic_launcher-playstore.png", png(plate(512)))
    for density, size in MIPMAPS.items():
        write(ANDROID / f"res/mipmap-{density}/ic_launcher.png", png(plate(size)))
    windows = ico(ICO_SIZES, WINDOWS_ART)
    write(ROOT / "windows/runner/resources/app_icon.ico", windows)
    write(ROOT / "assets/app_icon.ico", windows)
    # Desktop icons on Linux keep the margin of the macOS grid.
    linux = Image.new("RGBA", (512, 512))
    linux.paste(plate(412), (50, 50))
    write(ROOT / "linux/app_icon.png", png(linux))
    write(ROOT / "assets/app_icon.png", png(square(MASTER)))
    write(ROOT / "assets/app_icon_round.png", png(round_icon(180)))
    if WEB.is_dir():
        build_web()


if __name__ == "__main__":
    main()
