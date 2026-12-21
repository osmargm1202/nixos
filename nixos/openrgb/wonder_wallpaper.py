"""Read the active desktop wallpaper and reduce it to the Wonder LED grid."""

import ast
from dataclasses import dataclass
from functools import lru_cache
import json
import os
from pathlib import Path
import subprocess
import tomllib
from urllib.parse import unquote, urlsplit

from wonder_layout import RASTER_HEIGHT, RASTER_WIDTH, led_frame, sample_led_colors

RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
VIDEO_SUFFIXES = {".avi", ".m4v", ".mkv", ".mov", ".mp4", ".webm"}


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


def gnome_primary():
    _, displays, logical_monitors, _ = json.loads(command(
        "busctl", "--user", "--json=short", "call", "org.gnome.Mutter.DisplayConfig",
        "/org/gnome/Mutter/DisplayConfig", "org.gnome.Mutter.DisplayConfig", "GetCurrentState",
    ))["data"]
    primary = next((monitor for monitor in logical_monitors if monitor[4]), None)
    if primary is None or not primary[5]:
        return None
    display = next((display for display in displays if display[0] == primary[5][0]), None)
    if display is None:
        return None
    mode = next((mode for mode in display[1] if mode[6].get("is-current", {}).get("data")), None)
    if mode is not None:
        return {"name": display[0][0], "width": mode[1], "height": mode[2], "transform": primary[3]}
    return None


def gnome_wallpaper():
    dark = command("gsettings", "get", "org.gnome.desktop.interface", "color-scheme").strip() == "'prefer-dark'"
    keys = ("picture-uri-dark", "picture-uri") if dark else ("picture-uri",)
    for key in keys:
        uri = urlsplit(ast.literal_eval(command("gsettings", "get", "org.gnome.desktop.background", key).strip()))
        if uri.scheme == "file" and uri.netloc in ("", "localhost"):
            path = unquote(uri.path)
            if Path(path).is_file():
                return path
    return None


def text_path(file):
    try:
        return file.read_text().strip()
    except OSError:
        return None


def awww_wallpaper(cache, output, namespace=""):
    matches = []
    for file in (cache / "awww").glob(f"*/{output}"):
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
        return awww_wallpaper(hub / "cache", output, "orgm-hyde") or text_path(hub / "wallpaper")
    if mode == "ml4w":
        return awww_wallpaper(hub / "cache", output)
    if mode == "minflair":
        current = awww_wallpaper(hub / ".cache", output, "orgm-minflair")
        if current and Path(current).is_file():
            return current
        saved = text_path(hub / ".cache/quickshell/current_wallpaper")
        return str(hub / "Pictures/Wallpapers" / saved) if saved else None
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
    if desktop not in ("hyprland", "gnome"):
        return None
    if desktop == "hyprland" and (RUNTIME / "orgm-shell-preview.switching").exists():
        return None
    try:
        monitor = gnome_primary() if desktop == "gnome" else hyprland_primary()
        if monitor is None:
            return None
        output = monitor["name"]
        if desktop == "gnome":
            source = gnome_wallpaper()
        else:
            mode = text_path(RUNTIME / "orgm-shell-preview.mode") or "base"
            source = wallpaper_path(mode, output)
        if not source:
            return None
        path = Path(source).expanduser().resolve(strict=True)
        width, height = monitor["width"], monitor["height"]
        if monitor.get("transform", 0) % 2:
            width, height = height, width
        if path.is_file() and width > 0 and height > 0:
            return Wallpaper(path, output, width, height, path.stat().st_mtime_ns)
    except (OSError, ValueError, KeyError, SyntaxError, subprocess.SubprocessError):
        pass
    return None


@lru_cache(maxsize=8)
def wallpaper_raster(wallpaper):
    width, height = wallpaper.width, wallpaper.height
    # Use the central crop shown on the display, then average the region for
    # each physical key. The first second of video is skipped to
    # avoid the black frames present at the start of some wallpaper loops.
    filters = (
        rf"crop=w=min(iw\,ih*{width}/{height}):h=min(ih\,iw*{height}/{width}):exact=1,"
        f"scale={RASTER_WIDTH}:{RASTER_HEIGHT}:flags=area,format=rgb24"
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
        if len(frame) == RASTER_WIDTH * RASTER_HEIGHT * 3:
            return frame
    return None


@lru_cache(maxsize=8)
def wallpaper_pixels(wallpaper):
    raster = wallpaper_raster(wallpaper)
    if raster is not None:
        return led_frame(sample_led_colors(raster, RASTER_WIDTH, RASTER_HEIGHT))
    return None
