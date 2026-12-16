"""Map desktop shortcuts containing Super to the WK75's physical LEDs."""

import ast
from configparser import ConfigParser
import json
import re
import subprocess

from wonder_effects import KEY_NAMES
from wonder_layout import KEYS


KEY_OFFSETS = {name: index * 4 + 1 for name, index, *_ in KEYS}
MODIFIERS = ("left_win", "left_alt", "right_alt", "left_shift", "right_shift")
MODIFIER_BLUE = (0, 100, 255)
SHORTCUT_RED = (255, 0, 0)
KEYSYM_ALIASES = {
    "escape": "esc", "return": "enter", "delete": "del", "equal": "equals",
    "prior": "page_up", "next": "page_down", "grave": "~", "above_tab": "~",
    "bracketleft": "left_bracket", "bracketright": "right_bracket",
}
GNOME_SCHEMAS = (
    "org.gnome.desktop.wm.keybindings",
    "org.gnome.shell.keybindings",
    "org.gnome.mutter.keybindings",
    "org.gnome.settings-daemon.plugins.media-keys",
)
MEDIA_PATH = "/org/gnome/settings-daemon/plugins/media-keys/"
SUPER = re.compile(r"<super>", re.IGNORECASE)
MODIFIER_PREFIX = re.compile(r"^(?:<[^>]+>)+")
HYPR_SUPER = 1 << 6


def command(*args):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=0.4, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def variant(value):
    try:
        return ast.literal_eval(value.strip().removeprefix("@as "))
    except (ValueError, SyntaxError):
        return None


def super_key(accelerator):
    match = MODIFIER_PREFIX.match(accelerator)
    if match and SUPER.search(match[0]):
        return accelerator[match.end():]
    return None


def gnome_keys():
    values = []
    for schema in GNOME_SCHEMAS:
        values += [
            line.split(maxsplit=2)[-1] for line in command("gsettings", "list-recursively", schema).splitlines()
            if SUPER.search(line)
        ]

    # Extension and media-key schemas may be private to the GNOME app on NixOS.
    media = ConfigParser(interpolation=None)
    media.read_string(command("dconf", "dump", MEDIA_PATH))
    media_keys = media["/"] if media.has_section("/") else {}
    values.extend(value for value in media_keys.values() if SUPER.search(value))
    paths = variant(media_keys.get("custom-keybindings", "[]"))
    for path in paths if isinstance(paths, list) else []:
        if not isinstance(path, str) or not path.startswith(MEDIA_PATH + "custom-keybindings/"):
            continue
        section = path.removeprefix(MEDIA_PATH).rstrip("/")
        custom = media[section] if media.has_section(section) else {}
        if variant(custom.get("command", "")):
            values.append(custom.get("binding", ""))

    if "clipboard-indicator@tudmotu.com" in command("gnome-extensions", "list", "--enabled").splitlines():
        clipboard = "/org/gnome/shell/extensions/clipboard-indicator/"
        if command("dconf", "read", clipboard + "enable-keybindings").strip() != "false":
            values.append(command("dconf", "read", clipboard + "toggle-menu"))

    keys = set()
    for value in values:
        bindings = variant(value)
        if isinstance(bindings, str):
            bindings = [bindings]
        for accelerator in bindings if isinstance(bindings, list) else []:
            if isinstance(accelerator, str):
                key = super_key(accelerator)
                if key:
                    keys.add(key)
    return keys


def hyprland_keys(output):
    keys = set()
    for bind in json.loads(output or "[]"):
        if not bind.get("modmask", 0) & HYPR_SUPER or bind.get("submap", "") not in ("", "reset") or bind.get("mouse"):
            continue
        key = bind.get("key", "")
        keycode = bind.get("keycode", 0)
        if keycode > 0:
            key = KEY_NAMES.get(keycode - 8, "")
        keys.add(key)
    return keys


def shortcut_colors(desktop):
    if desktop == "gnome":
        keys = gnome_keys()
    elif desktop == "hyprland":
        keys = hyprland_keys(command("hyprctl", "-j", "binds"))
    else:
        return {}
    names = {KEYSYM_ALIASES.get(key.lower(), key.lower()) for key in keys}
    colors = {KEY_OFFSETS[name]: SHORTCUT_RED for name in names & KEY_OFFSETS.keys()}
    if colors:
        colors.update({KEY_OFFSETS[name]: MODIFIER_BLUE for name in MODIFIERS})
    return colors
