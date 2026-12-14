"""Read the active Hyprland wallpaper and reduce it to the Wonder LED grid."""

from dataclasses import dataclass
from functools import lru_cache
import json
import os
from pathlib import Path
import subprocess
import tomllib


RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
VIDEO_SUFFIXES = {".avi", ".m4v", ".mkv", ".mov", ".mp4", ".webm"}
COLUMNS = 18
ROWS = 7
LED_COUNT = 128


@dataclass(frozen=True)
class Wallpaper:
    path: Path
    output: str
    width: int
    height: int
    modified_ns: int


def command(*args):
    return subprocess.run(
        args, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, check=True, timeout=0.6
    ).stdout


def hyprland_primary():
    monitors = [item for item in json.loads(command("hyprctl", "-j", "monitors"))
                if not item.get("disabled") and item.get("mirrorOf") in (None, "", "none")]
    if not monitors:
        return None
    try:
        preferred = json.loads(command("hyprctl", "-j", "getoption", "cursor:default_monitor")).get("str")
    except (OSError, ValueError, subprocess.SubprocessError):
        preferred = None
    return min(monitors, key=lambda item: (
        preferred not in (item["name"], f"desc:{item.get('description', '')}"),
        abs(item.get("x", 0)) + abs(item.get("y", 0)),
    ))


def text_path(file):
    try:
        return file.read_text().strip()
    except OSError:
        return None


def awww_wallpaper(hub, output, namespace=""):
    matches = []
    for file in (hub / "cache/awww").glob(f"*/{output}"):
        try:
            fields = file.read_text().split("\0")
            if len(fields) >= 4 and fields[0] == namespace:
                matches.append((file.stat().st_mtime_ns, fields[-1]))
        except OSError:
            continue
    return max(matches, default=(0, None))[1]


def wallpaper_path(mode, output):
    trials = STATE / "orgm-shell-trials"
    hub = trials / mode
    if mode == "noctalia":
        with (hub / "state/noctalia/settings.toml").open("rb") as source:
            settings = tomllib.load(source).get("wallpaper", {})
        paths = (settings.get("monitors", {}).get(output, {}), settings.get("default", {}), settings.get("last", {}))
        return next((entry["path"] for entry in paths if entry.get("path")), None)
    if mode == "caelestia":
        directory = hub / "state/caelestia/wallpaper"
        current = directory / "current"
        return str(current) if current.is_file() else text_path(directory / "path.txt")
    if mode == "hyde":
        return awww_wallpaper(hub, output, "orgm-hyde") or text_path(hub / "wallpaper")
    if mode == "ml4w":
        return awww_wallpaper(hub, output)
    if mode == "base":
        try:
            outputs = json.loads(command("skwd-helm", "current", "--json")).get("outputs", [])
            for item in outputs:
                if item.get("name") == output and item.get("connected") and item.get("path"):
                    return item["path"]
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        legacy = STATE / "hypr-wallpaper"
        for file in (legacy / "monitors" / f"{output}.state", legacy / "current"):
            fields = (text_path(file) or "").splitlines()
            for field in fields:
                field = field.removeprefix("path=")
                if field.startswith("/") and Path(field).is_file():
                    return field
    return None


def current_wallpaper():
    desktop = os.environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")[0]
    if desktop != "hyprland" or (RUNTIME / "orgm-shell-preview.switching").exists():
        return None
    mode = text_path(RUNTIME / "orgm-shell-preview.mode") or "base"
    try:
        monitor = hyprland_primary()
        if monitor is None:
            return None
        output = monitor["name"]
        source = wallpaper_path(mode, output)
        if not source:
            return None
        path = Path(source).expanduser().resolve(strict=True)
        width, height = monitor["width"], monitor["height"]
        if monitor.get("transform", 0) % 2:
            width, height = height, width
        if path.is_file() and width > 0 and height > 0:
            return Wallpaper(path, output, width, height, path.stat().st_mtime_ns)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass
    return None


@lru_cache(maxsize=8)
def wallpaper_pixels(wallpaper):
    width, height = wallpaper.width, wallpaper.height
    # Use the central crop shown on the display, then average the region for
    # each position in the LED grid. The first second of video is skipped to
    # avoid the black frames present at the start of some wallpaper loops.
    filters = (
        rf"crop=w=min(iw\,ih*{width}/{height}):h=min(ih\,iw*{height}/{width}):exact=1,"
        f"scale={COLUMNS}:{ROWS}:flags=area,format=rgb24"
    )
    decoder = os.environ.get("WONDER_FFMPEG", "ffmpeg")
    seeks = (1, 0) if wallpaper.path.suffix.lower() in VIDEO_SUFFIXES else (0,)
    for second in seeks:
        seek = ["-ss", str(second)] if second else []
        try:
            frame = subprocess.run(
                [decoder, "-nostdin", "-v", "error", "-protocol_whitelist", "file", *seek,
                 "-i", str(wallpaper.path), "-map", "0:v:0", "-vf", filters, "-frames:v", "1",
                 "-threads", "1", "-f", "rawvideo", "pipe:1"],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True, timeout=3,
            ).stdout
        except (OSError, subprocess.SubprocessError):
            continue
        if len(frame) == COLUMNS * ROWS * 3:
            # Firmware indices are provisionally interpreted in row order.
            # Index 1 is the first grid position. Fill unused packet entries
            # with edge colors so the packet always contains 128 LED slots.
            pixels = bytearray()
            for index in range(LED_COUNT):
                offset = min(max(0, index - 1), COLUMNS * ROWS - 1) * 3
                pixels.extend((index, *frame[offset:offset + 3]))
            return bytes(pixels)
    return None
