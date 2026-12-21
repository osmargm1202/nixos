"""Apply the Wonder keyboard's volatile lighting and transient effects."""

import ast
from collections import deque
import colorsys
from concurrent.futures import ThreadPoolExecutor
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

from wonder_effects import Effects, KeyInput
from wonder_layout import KEYS, KEY_LEDS, LED_COUNT, led_frame, sample_led_colors
from wonder_shortcuts import shortcut_colors
from wonder_terminal import terminal_program
from wonder_wallpaper import current_wallpaper, wallpaper_pixels


HID_SET_FEATURE = 0xC0414806  # Linux HIDIOCSFEATURE(65)
HID_GET_FEATURE = 0xC0414807  # Linux HIDIOCGFEATURE(65)
WONDER_DESCRIPTOR = bytes.fromhex("0613ff0901a101150026ff007508954009028102090391020a00ffb102c0")
HID_PAYLOAD_SIZE = 64
LIVE_LED_OFFSETS = tuple(index * 4 for _, index, *_ in KEYS)
# The WK75 driver waits before each command, including the frame commit.
COMMAND_SETTLE = 0.005
PACKET_SETTLE = 0.004
FRAME_PERIOD = 0.10
EFFECT_FRAME_PERIOD = 0.075
FOCUS_PERIOD = 0.40
WALLPAPER_PERIOD = 1.0
SHORTCUT_PERIOD = 10.0
SEAT_PERIOD = 0.5
CONSOLE_COLOR = "#807060"
RGB_LITERAL = re.compile(r"#[0-9a-fA-F]{6}")
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
PREVIEW_SIGNALS = {
    signal.SIGUSR1: "inverted fade",
    signal.SIGUSR2: "short rainbow",
    signal.SIGRTMIN: "full rainbow",
    signal.SIGRTMIN + 1: "shortcut fade",
}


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


def hyprland_idle_marker():
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    return RUNTIME / "hypr" / signature / "wonder-rgb.idle" if signature else None


class Wonder:
    def __init__(self, node):
        self.fd = os.open(node, os.O_RDWR | os.O_NOFOLLOW)
        try:
            fcntl.flock(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            os.close(self.fd)
            raise
        self.node = node
        self.live_confirmed = False

    def close(self):
        os.close(self.fd)

    def send(self, data):
        fcntl.ioctl(self.fd, HID_SET_FEATURE, b"\0" + data.ljust(HID_PAYLOAD_SIZE, b"\0"))

    def command(self, command, count=0):
        time.sleep(COMMAND_SETTLE)
        self.send(bytes((4, command, 0, 0, 0, 0, 0, 0, count)))
        acknowledged = bytes((4, command, 0, 1))
        for _ in range(4):
            time.sleep(COMMAND_SETTLE)
            reply = bytearray(HID_PAYLOAD_SIZE + 1)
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
        # The wire format packs the physical keys first and zero-pads the rest.
        frame = b"".join(pixels[offset:offset + 4] for offset in LIVE_LED_OFFSETS)
        frame = frame.ljust(LED_COUNT * 4, b"\0")
        stage = "begin"
        try:
            self.command(0x20, len(frame) // HID_PAYLOAD_SIZE)
            time.sleep(COMMAND_SETTLE)
            for offset in range(0, len(frame), HID_PAYLOAD_SIZE):
                stage = f"data report {offset // HID_PAYLOAD_SIZE + 1}"
                self.send(frame[offset:offset + HID_PAYLOAD_SIZE])
                time.sleep(PACKET_SETTLE)
            stage = "commit"
            self.command(0x02)
        except OSError as error:
            raise OSError(f"RGB frame {stage}: {error}") from error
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


def active_graphical_user(loginctl):
    """Return the foreground desktop user, an empty string, or None on failure."""
    try:
        session = run(loginctl, "show-seat", "seat0", "-p", "ActiveSession", "--value").strip()
        if not session:
            return ""
        properties = run(
            loginctl, "show-session", session, "-p", "Type", "-p", "Class", "-p", "Name"
        )
    except (OSError, subprocess.SubprocessError):
        return None
    values = dict(line.split("=", 1) for line in properties.splitlines() if "=" in line)
    if values.get("Type") in ("wayland", "x11") and values.get("Class", "").startswith("user"):
        return values.get("Name")
    return ""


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
    key_color = profile.get("keyColor", rule["color"])
    modifier_color = profile.get("modifierColor", key_color)
    if not all(RGB_LITERAL.fullmatch(value) for value in (background, key_color, modifier_color)):
        raise ValueError(f"{rule['name']}: keyProfile requires hex colors")
    frame = bytearray(pixels_for(background, 0))
    # Modifiers are painted last so a key listed in both groups reads as a modifier.
    for group, color in (("keys", key_color), ("modifiers", modifier_color)):
        foreground = bytes.fromhex(color[1:])
        for key in profile.get(group, []):
            if key not in KEY_LEDS:
                raise ValueError(f"{rule['name']}: unknown key {key!r}")
            offset = KEY_LEDS[key] * 4 + 1
            frame[offset:offset + 3] = foreground
    return bytes(frame)


class Profile:
    def __init__(self, rules, visuals):
        self.rules = rules
        self.visuals = visuals
        self.previous = None
        self.next_wallpaper = 0
        self.background = None
        self.wallpaper = None

    def refresh(self, now, refresh_wallpaper):
        name, color = app_color(self.rules, focused_app())
        mode, art = self.visuals.get(name, ("", None))
        if color is None:
            if refresh_wallpaper or now >= self.next_wallpaper:
                self.next_wallpaper = now + WALLPAPER_PERIOD
                candidate = current_wallpaper()
                if candidate is not None and candidate != self.wallpaper:
                    candidate_pixels = wallpaper_pixels(candidate)
                    if candidate_pixels is not None:
                        self.background, self.wallpaper = candidate_pixels, candidate
            wallpaper = self.wallpaper
            name = f"wallpaper ({wallpaper.output}): {wallpaper.path.name}" if wallpaper else "onboard profile"
        target = name, color
        if target != self.previous:
            print(f"Wonder lighting: {name} {mode}", flush=True)
            self.previous = target
        return color, art, self.background


def load_profile_config(rules_path):
    override = CONFIG_HOME / "openrgb/wonder-profiles.json"
    if override.is_file():
        rules_path = override
    return json.loads(rules_path.read_text())


def load_profile(rules_path):
    default_icons = rules_path.with_name("wonder-icons.json")
    config = load_profile_config(rules_path)
    rules = config["applications"]
    artwork = load_app_art(default_icons)
    visuals = {}
    for rule in rules:
        if rule["color"] != "rainbow" and not RGB_LITERAL.fullmatch(rule["color"]):
            raise ValueError(f"Invalid Wonder color for {rule['name']}")
        visuals[rule["name"]] = application_visual(config, rule, artwork)
    return Profile(rules, visuals)


def load_effects(default_effects):
    override = CONFIG_HOME / "openrgb" / default_effects.name
    try:
        return Effects.load(override if override.is_file() else default_effects)
    except (OSError, ValueError, KeyError, TypeError, OverflowError) as error:
        print(f"Could not read Wonder effects: {error}", flush=True)
        return Effects()


def main():
    rules_path = Path(sys.argv[1])
    console = "--console" in sys.argv[2:]
    loginctl = os.environ.get("WONDER_LOGINCTL")
    desktop_user = os.environ.get("WONDER_DESKTOP_USER")
    profile = None if console else load_profile(rules_path)
    effects_path = rules_path.with_name("wonder-effects.json")
    effects = Effects.load(effects_path) if console else load_effects(effects_path)
    # Wallpaper decoding and desktop queries can outlast an animation frame.
    worker = ThreadPoolExecutor(max_workers=1)
    refresh = None
    refresh_wallpaper = True
    keyboard = None
    key_input = None
    input_error = None
    next_input = 0
    next_focus = 0
    color = CONSOLE_COLOR if console else None
    art = background = None
    desktop = os.environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")[0]
    key_colors = {}
    next_shortcuts = 0
    last_frame = None
    keepalive = 0
    periodic_confirmed = set()
    idle_marker = None if console else hyprland_idle_marker()
    idle = False
    dark_frame = pixels_for("#000000", 0)
    stopping = False
    previews = deque(maxlen=1)
    foreground = not console
    next_seat = 0

    def stop(_signal, _frame):
        nonlocal stopping
        stopping = True

    def request_preview(signum, _frame):
        previews.append(PREVIEW_SIGNALS[signum])

    def refresh_scene(now, refresh_wallpaper):
        nonlocal next_shortcuts
        scene = profile.refresh(now, refresh_wallpaper)
        colors = None
        if now >= next_shortcuts and desktop in ("hyprland", "gnome"):
            next_shortcuts = now + SHORTCUT_PERIOD
            try:
                colors = shortcut_colors(desktop)
            except ValueError:
                pass
        return scene, colors

    # Let an in-flight packet sequence finish before the next process takes over.
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    for signum in PREVIEW_SIGNALS:
        signal.signal(signum, request_preview)
    try:
        while not stopping:
            now = time.monotonic()
            wall_now = time.time()
            preview = previews.popleft() if previews else None
            if loginctl and now >= next_seat:
                active_user = active_graphical_user(loginctl)
                next_seat = now + SEAT_PERIOD
                if active_user is not None:
                    foreground = (active_user != desktop_user) if console else (active_user == desktop_user)
            if not foreground:
                if keyboard is not None:
                    keyboard.close()
                    keyboard = None
                if key_input is not None:
                    key_input.close()
                    key_input = None
                time.sleep(SEAT_PERIOD)
                continue
            if keyboard is None:
                node = find_keyboard()
                if node is None:
                    if preview is not None:
                        print(f"Wonder preview {preview}: keyboard unavailable", flush=True)
                    time.sleep(SEAT_PERIOD)
                    continue
                try:
                    keyboard = Wonder(node)
                except BlockingIOError:
                    time.sleep(SEAT_PERIOD)
                    continue
                except OSError as error:
                    print(f"Wonder {node}: {error}", flush=True)
                    time.sleep(5)
                    continue
                effects.reset(now, wall_now=wall_now)
                next_input = 0
                input_error = None
                last_frame = None
                periodic_confirmed.clear()
            is_idle = idle_marker is not None and idle_marker.is_file()
            if idle != is_idle:
                idle = is_idle
                effects.reset(now, wall_now=wall_now)
                next_focus = next_input = 0
                refresh_wallpaper = True
                if key_input is not None:
                    key_input.close()
                    key_input = None
                print(f"Wonder lighting: {'idle off' if idle else 'resumed'}", flush=True)
            if idle:
                # Keep sending black frames so the onboard profile stays suppressed.
                base = pixels = dark_frame
            else:
                if preview is not None:
                    status = "started" if effects.preview(preview, now) else "effect unavailable"
                    print(f"Wonder preview {preview}: {status}", flush=True)
                if refresh is not None and refresh.done():
                    (color, art, background), colors = refresh.result()
                    if colors is not None:
                        key_colors = colors
                    refresh = None
                if profile is not None and refresh is None and now >= next_focus:
                    refresh = worker.submit(refresh_scene, now, refresh_wallpaper)
                    refresh_wallpaper = False
                    next_focus = now + FOCUS_PERIOD
                if not console and effects.on_key_press and key_input is None and now >= next_input:
                    next_input = now + 2
                    try:
                        key_input = KeyInput(keyboard.node)
                        print(f"Wonder {key_input.node}: key effect {effects.key_press_effect} ready", flush=True)
                        input_error = None
                    except OSError as error:
                        if str(error) != input_error:
                            input_error = str(error)
                            print(f"Wonder key effects unavailable: {input_error}", flush=True)
                if key_input is not None:
                    try:
                        for position in key_input.presses():
                            effects.press(position, now)
                    except OSError:
                        key_input.close()
                        key_input = None
                        next_input = now + 2
                base = app_pixels(color, art, now) if color else background
                pixels = effects.render(base, dark_frame, now, shortcut_key_colors=key_colors, wall_now=wall_now)
            if pixels is not None and (pixels != last_frame or now >= keepalive):
                try:
                    keyboard.live(pixels)
                    keepalive = now + FRAME_PERIOD
                    last_frame = pixels
                    if effects.active is not None and pixels != (base or dark_frame):
                        effect, _ = effects.active
                        variant = effect.name, effect.width, effect.bitmap, effect.rgb
                        if variant not in periodic_confirmed:
                            label = f"{effect.name} (width {effect.width:g})" if effect.name == "rainbowSweep" else effect.name
                            print(f"Wonder: {label} frame acknowledged", flush=True)
                            periodic_confirmed.add(variant)
                except OSError as error:
                    print(f"Wonder {keyboard.node}: {error}", flush=True)
                    keyboard.close()
                    keyboard = None
                    if key_input is not None:
                        key_input.close()
                        key_input = None
                    time.sleep(2)
                    continue
            elif not keyboard.node.exists():
                keyboard.close()
                keyboard = None
                if key_input is not None:
                    key_input.close()
                    key_input = None
            if pixels is None:
                last_frame = None
            period = EFFECT_FRAME_PERIOD if key_input is not None or effects.active else FRAME_PERIOD
            time.sleep(max(0, now + period - time.monotonic()))
    finally:
        if key_input is not None:
            key_input.close()
        if keyboard is not None:
            keyboard.close()
        worker.shutdown()


if __name__ == "__main__":
    main()
