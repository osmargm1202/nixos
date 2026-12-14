"""Apply the Wonder keyboard's volatile lighting to the focused application."""

import ast
import colorsys
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import time

from wonder_layout import KEY_LEDS, LED_COUNT, led_frame, sample_led_colors
from wonder_terminal import terminal_program
from wonder_wallpaper import current_wallpaper, wallpaper_pixels


HID_SET_FEATURE = 0xC0414806  # Linux HIDIOCSFEATURE(65)
HID_GET_FEATURE = 0xC0414807  # Linux HIDIOCGFEATURE(65)
WONDER_DESCRIPTOR = bytes.fromhex("0613ff0901a101150026ff007508954009028102090391020a00ffb102c0")
FRAME_PERIOD = 0.10
FOCUS_PERIOD = 0.40
WALLPAPER_PERIOD = 1.0
RGB_LITERAL = re.compile(r"#[0-9a-fA-F]{6}")
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))


def find_keyboard():
    for entry in Path("/sys/class/hidraw").glob("hidraw*"):
        try:
            info = (entry / "device/uevent").read_text().splitlines()
            if "HID_ID=0003:00000C45:00008007" in info and (
                (entry / "device/report_descriptor").read_bytes() == WONDER_DESCRIPTOR
            ):
                return Path("/dev") / entry.name
        except OSError:
            continue
    return None


class Wonder:
    def __init__(self, node):
        self.fd = os.open(node, os.O_RDWR | os.O_NOFOLLOW)
        self.node = node
        self.live_confirmed = False

    def close(self):
        os.close(self.fd)

    def send(self, data):
        fcntl.ioctl(self.fd, HID_SET_FEATURE, b"\0" + data.ljust(64, b"\0"))

    def command(self, command, count=0):
        self.send(bytes((4, command, 0, 0, 0, 0, 0, 0, count)))
        acknowledged = bytes((4, command, 0, 1))
        for _ in range(4):
            time.sleep(0.005)
            reply = bytearray(65)
            fcntl.ioctl(self.fd, HID_GET_FEATURE, reply)
            if reply[1:5] == acknowledged:
                return
            # The controller can echo the command or report busy before its ACK.
            if reply[1:4] != acknowledged[:3] or reply[4] not in (0, 0xff):
                break
        raise OSError(f"unexpected Wonder response to {command:#04x}: {reply[1:12].hex(' ')}")

    def live(self, pixels):
        # This is the firmware's live frame path. It reverts to the onboard
        # profile when frames stop. The persistent 0xf0 command is never used.
        self.command(0x20, 8)
        for offset in range(0, len(pixels), 64):
            self.send(pixels[offset:offset + 64])
            time.sleep(0.002)
        self.command(0x02)
        if not self.live_confirmed:
            print(f"Wonder {self.node}: live RGB frame acknowledged", flush=True)
            self.live_confirmed = True


def pixels_for(color, now):
    if color == "rainbow":
        palette = [
            tuple(round(255 * part) for part in colorsys.hsv_to_rgb((now / 8 + i / LED_COUNT) % 1, 1, 1))
            for i in range(LED_COUNT)
        ]
    else:
        palette = [bytes.fromhex(color[1:])] * LED_COUNT
    return b"".join(bytes((i, *rgb)) for i, rgb in enumerate(palette))


def hyprland_focus(signature):
    path = RUNTIME / "hypr" / signature / ".socket.sock"
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
        conn.settimeout(0.25)
        conn.connect(str(path))
        conn.sendall(b"j/activewindow")
        with conn.makefile("rb") as response:
            window = json.load(response)
    return window_identities(window, window.get("class"), window.get("initialClass"))


def window_identities(window, *classes):
    identities = list(classes)
    if any((identity or "").lower() == "kitty" for identity in classes):
        program = terminal_program(window.get("pid"), window.get("title") or window.get("name"))
        if program:
            identities.insert(0, program)
    return identities


def run(*command):
    return subprocess.run(command, capture_output=True, text=True, timeout=0.4, check=True).stdout


def tree_focus(tree):
    if tree.get("focused"):
        return tree
    for child in tree.get("nodes", []) + tree.get("floating_nodes", []):
        match = tree_focus(child)
        if match:
            return match
    return {}


def focused_app():
    desktop = os.environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")[0]
    try:
        if desktop == "hyprland":
            return hyprland_focus(os.environ["HYPRLAND_INSTANCE_SIGNATURE"])
        if desktop == "niri":
            window = json.loads(run("niri", "msg", "--json", "focused-window")) or {}
            return window_identities(window, window.get("app_id"))
        if desktop in {"sway", "i3"}:
            command = "swaymsg" if desktop == "sway" else "i3-msg"
            window = tree_focus(json.loads(run(command, "-t", "get_tree")))
            return window_identities(window, window.get("app_id"), (window.get("window_properties") or {}).get("class"))
        if desktop == "gnome":
            reply = run("gdbus", "call", "--session", "--dest", "org.gnome.Shell",
                        "--object-path", "/org/orgm/DesktopMenus",
                        "--method", "org.orgm.DesktopMenus.GetFocusedApps")
            return json.loads(ast.literal_eval(reply.strip())[0])
        if not os.environ.get("WAYLAND_DISPLAY") and os.environ.get("DISPLAY"):
            active = run("xprop", "-root", "_NET_ACTIVE_WINDOW").split()[-1]
            return re.findall(r'"([^"]+)"', run("xprop", "-id", active, "WM_CLASS"))
    except (KeyError, ValueError, SyntaxError, OSError, subprocess.SubprocessError):
        pass
    return []


def app_color(rules, identities):
    for identity in filter(None, identities):
        for rule in rules:
            for match in rule["match"]:
                if re.search(r"(?<![a-z0-9])" + re.escape(match) + r"(?![a-z0-9])", identity.lower()):
                    return rule["name"], rule["color"]
    return None, None


def load_app_art(default_file):
    override = CONFIG_HOME / "openrgb/wonder-icons.json"
    source = override if override.is_file() else default_file
    try:
        return json.loads(source.read_text())
    except (OSError, ValueError) as error:
        print(f"Could not read Wonder artwork: {error}", flush=True)
        return {}


def application_visual(config, rule, artwork):
    mode = rule.get("mode")
    if mode is None:
        if "keyProfile" in rule:
            mode = "keys"
        else:
            mode = "logo" if config.get("appTheme") == "icons" else "color"
    if mode == "keys":
        return mode, key_profile_pixels(rule)
    if mode == "color":
        return mode, None

    section = {"logo": "icons", "image": "images"}.get(mode)
    if section is None:
        raise ValueError(f"{rule['name']}: unknown Wonder mode {mode!r}")
    try:
        entry = artwork.get(section, {}).get(rule["name"])
        if entry is not None:
            return mode, decode_app_icon(entry)
        if mode == "image":
            print(f"Wonder {rule['name']}: no compiled image, using the configured color", flush=True)
    except (ValueError, KeyError, TypeError, AttributeError) as error:
        print(f"Could not read Wonder {mode} for {rule['name']}: {error}", flush=True)
    return "color", None


def decode_app_icon(icon):
    if "ledRgb" in icon:
        return led_frame(bytes.fromhex(icon["ledRgb"]))
    if "typingLeds" not in icon:
        # Accept older locally generated icon themes.
        return led_frame(sample_led_colors(bytes.fromhex(icon["rgb"]), 18, 7))
    data = bytes.fromhex(icon["typingLeds"])
    points = tuple(tuple(data[i:i + 6]) for i in range(0, len(data), 6))
    if not points or any(len(point) != 6 or point[0] >= LED_COUNT for point in points):
        raise ValueError("Invalid Wonder typing-block LED map")
    return points


def app_pixels(color, icon, now):
    if isinstance(icon, bytes):
        return icon
    base = pixels_for(color, now)
    if not icon:
        return base
    frame = bytearray(base)
    for index, shade, red, green, blue, alpha in icon:
        offset = index * 4 + 1
        for channel, foreground in enumerate((red, green, blue), offset):
            background = frame[channel] * shade // 255
            frame[channel] = (foreground * alpha + background * (255 - alpha) + 127) // 255
    return bytes(frame)


def key_profile_pixels(rule):
    profile = rule["keyProfile"]
    background = profile["background"]
    if not RGB_LITERAL.fullmatch(background) or not RGB_LITERAL.fullmatch(rule["color"]):
        raise ValueError(f"{rule['name']}: keyProfile requires two hex colors")
    frame = bytearray(pixels_for(background, 0))
    foreground = bytes.fromhex(rule["color"][1:])
    for key in profile["keys"]:
        if key not in KEY_LEDS:
            raise ValueError(f"{rule['name']}: unknown key {key!r}")
        offset = KEY_LEDS[key] * 4 + 1
        frame[offset:offset + 3] = foreground
    return bytes(frame)


def main():
    rules_path = Path(sys.argv[1])
    default_icons = rules_path.with_name("wonder-icons.json")
    override = CONFIG_HOME / "openrgb/wonder-profiles.json"
    if override.is_file():
        rules_path = override
    config = json.loads(rules_path.read_text())
    rules = config["applications"]
    artwork = load_app_art(default_icons)
    visuals = {}
    for rule in rules:
        if rule["color"] != "rainbow" and not RGB_LITERAL.fullmatch(rule["color"]):
            raise ValueError(f"Invalid Wonder color for {rule['name']}")
        visuals[rule["name"]] = application_visual(config, rule, artwork)
    keyboard = None
    previous = None
    next_focus = 0
    next_wallpaper = 0
    background = None
    wallpaper = None
    color = None
    art = None
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    idle_marker = RUNTIME / "hypr" / signature / "wonder-rgb.idle" if signature else None
    idle = False
    dark_frame = pixels_for("#000000", 0)
    stopping = False

    def stop(_signal, _frame):
        nonlocal stopping
        stopping = True

    # Let an in-flight packet sequence finish before the next process takes over.
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        while not stopping:
            now = time.monotonic()
            if keyboard is None:
                node = find_keyboard()
                if node is None:
                    time.sleep(2)
                    continue
                try:
                    keyboard = Wonder(node)
                except OSError as error:
                    print(f"Wonder {node}: {error}", flush=True)
                    time.sleep(5)
                    continue
            is_idle = idle_marker is not None and idle_marker.is_file()
            if idle != is_idle:
                idle = is_idle
                next_focus = next_wallpaper = 0
                print(f"Wonder lighting: {'idle off' if idle else 'resumed'}", flush=True)
            if not idle and now >= next_focus:
                next_focus = now + FOCUS_PERIOD
                name, color = app_color(rules, focused_app())
                mode, art = visuals.get(name, ("", None))
                if color is None:
                    if now >= next_wallpaper:
                        next_wallpaper = now + WALLPAPER_PERIOD
                        candidate = current_wallpaper()
                        if candidate is not None and candidate != wallpaper:
                            candidate_pixels = wallpaper_pixels(candidate)
                            if candidate_pixels is not None:
                                background, wallpaper = candidate_pixels, candidate
                    name = f"wallpaper ({wallpaper.output}): {wallpaper.path.name}" if wallpaper else "onboard profile"
                target = name, color
                if target != previous:
                    print(f"Wonder lighting: {name} {mode}", flush=True)
                    previous = target
            if idle:
                # Keep sending black frames so the onboard profile stays suppressed.
                pixels = dark_frame
            else:
                pixels = app_pixels(color, art, now) if color else background
            if pixels is not None:
                try:
                    keyboard.live(pixels)
                except OSError as error:
                    print(f"Wonder {keyboard.node}: {error}", flush=True)
                    keyboard.close()
                    keyboard = None
                    time.sleep(2)
                    continue
            elif not keyboard.node.exists():
                keyboard.close()
                keyboard = None
            time.sleep(max(0, now + FRAME_PERIOD - time.monotonic()))
    finally:
        if keyboard is not None:
            keyboard.close()


if __name__ == "__main__":
    main()
