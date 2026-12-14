"""Compile logos and custom application images into portable Wonder LED frames."""

import argparse
import json
import os
from pathlib import Path
import subprocess

from wonder_layout import RASTER_HEIGHT, RASTER_WIDTH, sample_led_colors

ROOT = Path(__file__).resolve().parent
DATA = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
SYSTEM_DATA = Path("/run/current-system/sw/share")
USER_PROFILE = Path("/etc/profiles/per-user") / Path.home().name / "share"


def icon_path(aliases, roots):
    for alias in aliases:
        candidate = Path(alias).expanduser()
        if candidate.is_absolute():
            if candidate.is_file():
                return candidate
            continue
        if candidate.name != alias:
            continue
        for directory in roots:
            for extension in (".png", ".svg"):
                icon = directory / (alias + extension)
                if icon.is_file():
                    return icon
    return None


def image_data(path, rsvg):
    if path.suffix.lower() == ".svg":
        return subprocess.run(
            [rsvg, "--width=128", "--height=128", "--keep-aspect-ratio", str(path)],
            capture_output=True, timeout=10, check=True,
        ).stdout
    return path.read_bytes()


def icon_directories():
    subdirectories = ("hicolor/256x256/apps", "hicolor/128x128/apps", "Colloid/apps/scalable")
    return [base / "icons" / subdir for base in (DATA, USER_PROFILE, SYSTEM_DATA) for subdir in subdirectories]


def render(path, background, ffmpeg, rsvg, *, image=False):
    source = image_data(path, rsvg)
    content_width = RASTER_WIDTH if image else RASTER_HEIGHT
    filter_chain = (
        f"format=rgba,scale={content_width}:{RASTER_HEIGHT}:force_original_aspect_ratio=decrease:flags=area,"
        f"pad={RASTER_WIDTH}:{RASTER_HEIGHT}:(ow-iw)/2:(oh-ih)/2:color=black@0,format=rgba"
    )
    raw = subprocess.run(
        [ffmpeg, "-nostdin", "-v", "error", "-protocol_whitelist", "pipe", "-f", "image2pipe",
         "-i", "pipe:0", "-vf", filter_chain, "-frames:v", "1", "-threads", "1",
         "-f", "rawvideo", "pipe:1"],
        input=source, capture_output=True, timeout=10, check=True,
    ).stdout
    if len(raw) != RASTER_WIDTH * RASTER_HEIGHT * 4:
        raise ValueError(f"Unexpected raster dimensions from {path}")
    colors = bytearray()
    for red, green, blue, alpha in zip(raw[::4], raw[1::4], raw[2::4], raw[3::4]):
        for fg, bg in zip((red, green, blue), background):
            colors.append((fg * alpha + bg * (255 - alpha) + 127) // 255)
    return sample_led_colors(colors, RASTER_WIDTH, RASTER_HEIGHT, background).hex()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profiles", type=Path, default=ROOT / "wonder-profiles.json")
    parser.add_argument("--output", type=Path, default=ROOT / "wonder-icons.json")
    parser.add_argument("--icon-dir", type=Path, action="append", default=[])
    parser.add_argument("--app", help="Only rebuild this application, keeping other entries")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--rsvg", default="rsvg-convert")
    args = parser.parse_args()
    roots = args.icon_dir + icon_directories()
    profiles = json.loads(args.profiles.read_text())["applications"]
    if args.app:
        profiles = [profile for profile in profiles if profile["name"].casefold() == args.app.casefold()]
        if not profiles:
            parser.error(f"No existe el perfil {args.app!r}")
    artwork = json.loads(args.output.read_text()) if args.app and args.output.is_file() else {}
    for profile in profiles:
        name = profile["name"]
        color = profile["color"]
        background = tuple(channel // 12 for channel in bytes.fromhex(color[1:])) if color.startswith("#") else (8, 8, 8)
        aliases = profile.get("icon", [])
        if aliases:
            path = icon_path(aliases, roots)
            if path is None:
                raise SystemExit(f"No encuentro el logo para {name}: {', '.join(aliases)}")
            artwork.setdefault("icons", {})[name] = {
                "source": path.name, "ledRgb": render(path, background, args.ffmpeg, args.rsvg),
            }
            print(f"{name} (logo) · {path.name}")
        if "image" in profile:
            path = args.profiles.parent / Path(profile["image"]).expanduser()
            artwork.setdefault("images", {})[name] = {
                "source": path.name, "ledRgb": render(path, background, args.ffmpeg, args.rsvg, image=True),
            }
            print(f"{name} (imagen) · {path.name}")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    temporary = args.output.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(artwork, ensure_ascii=False, indent=2) + "\n")
    temporary.replace(args.output)


if __name__ == "__main__":
    main()
