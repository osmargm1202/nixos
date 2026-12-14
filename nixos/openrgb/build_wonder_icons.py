"""Build portable Wonder LED grids from the installed application icons."""

import argparse
import json
import os
from pathlib import Path
import subprocess

from wonder_wallpaper import COLUMNS, ROWS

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


def render(path, background, ffmpeg, rsvg):
    source = path.read_bytes()
    if path.suffix.lower() == ".svg":
        source = subprocess.run(
            [rsvg, "--width=128", "--height=128", "--keep-aspect-ratio", str(path)],
            capture_output=True, timeout=10, check=True,
        ).stdout
    filter_chain = (
        f"format=rgba,scale=10:{ROWS}:force_original_aspect_ratio=decrease:flags=area,"
        f"pad={COLUMNS}:{ROWS}:(ow-iw)/2:(oh-ih)/2:color=black@0,format=rgba"
    )
    raw = subprocess.run(
        [ffmpeg, "-nostdin", "-v", "error", "-protocol_whitelist", "pipe", "-f", "image2pipe",
         "-i", "pipe:0", "-vf", filter_chain, "-frames:v", "1", "-threads", "1",
         "-f", "rawvideo", "pipe:1"],
        input=source, capture_output=True, timeout=10, check=True,
    ).stdout
    if len(raw) != COLUMNS * ROWS * 4:
        raise ValueError(f"Unexpected raster dimensions from {path}")
    colors = bytearray()
    for red, green, blue, alpha in zip(raw[::4], raw[1::4], raw[2::4], raw[3::4]):
        for fg, bg in zip((red, green, blue), background):
            colors.append((fg * alpha + bg * (255 - alpha) + 127) // 255)
    return colors.hex()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profiles", type=Path, default=ROOT / "wonder-profiles.json")
    parser.add_argument("--output", type=Path, default=ROOT / "wonder-icons.json")
    parser.add_argument("--icon-dir", type=Path, action="append", default=[])
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--rsvg", default="rsvg-convert")
    args = parser.parse_args()
    subdirectories = ("hicolor/256x256/apps", "hicolor/128x128/apps", "Colloid/apps/scalable")
    roots = args.icon_dir + [
        base / "icons" / subdir for base in (DATA, USER_PROFILE, SYSTEM_DATA) for subdir in subdirectories
    ]
    profiles = json.loads(args.profiles.read_text())["applications"]
    icons = {}
    for profile in profiles:
        aliases = profile.get("icon", [])
        if not aliases:
            continue
        path = icon_path(aliases, roots)
        if path is None:
            raise SystemExit(f"No encuentro el icono para {profile['name']}: {', '.join(aliases)}")
        color = profile["color"]
        background = tuple(channel // 12 for channel in bytes.fromhex(color[1:])) if color.startswith("#") else (8, 8, 8)
        icons[profile["name"]] = {"source": path.name, "rgb": render(path, background, args.ffmpeg, args.rsvg)}
        print(f"{profile['name']}: {path.name}")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    temporary = args.output.with_suffix(".json.tmp")
    temporary.write_text(json.dumps({"icons": icons}, ensure_ascii=False, indent=2) + "\n")
    temporary.replace(args.output)


if __name__ == "__main__":
    main()
