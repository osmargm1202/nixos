#!/usr/bin/env python3
"""Notification and desktop RGB effects for the Logitech G213 keyboard.

With the shared lighting configuration, display desktop colors and effects in
the five areas. The standalone fallback has two layers over the OpenRGB profile:

- Ambient: while a mapped app's window is focused in Hyprland, the whole
  keyboard holds that app's color; focusing anything else reloads the
  saved .orp profile.
- Notification: desktop notifications from mapped apps blink the 5 G213
  areas (distinct colors per area, on/off) for a few seconds, then fall
  back to whatever ambient state is current.

The G213 exposes a single zone with 5 LEDs (Left, Middle, Right,
Arrow/Home, Numpad); "zones" refers to those LEDs. Direct writes only
reach the hardware in Direct mode, so it is forced before every effect.
Restoring is done by reloading the .orp file through the openrgb CLI —
the SDK server's color buffer is not a reliable snapshot of the profile.

Requires the OpenRGB SDK server (services.hardware.openrgb) plus
dbus-monitor and openrgb in PATH. Waits for the USB keyboard on
hosts where it is disconnected. Without a Hyprland
session the focus layer is skipped and only notifications work.
"""

import glob
import json
import os
import re
import signal
import socket
import struct
import subprocess
import threading
import time
from dataclasses import dataclass
from pathlib import Path

from openrgb import OpenRGBClient
from openrgb.utils import RGBColor

OFF = RGBColor(0, 0, 0)

EFFECT_SECONDS = 3.0
FRAME_SECONDS = 0.5  # on/off cadence; G213 writes are slow, keep this coarse
AMBIENT_WRITE_ATTEMPTS = 4
AMBIENT_WRITE_RETRY_SECONDS = 0.12
SERVER_RETRY_SECONDS = 5
DEVICE_NAME = "G213"
USB_HID_DEVICES = Path("/sys/bus/hid/devices")
SDK_ADDRESS = ("127.0.0.1", 6742)
SDK_HEADER = struct.Struct("<4sIII")
CONFIG_PATH = Path(__file__).with_name("apps.json")


@dataclass(frozen=True)
class ApplicationRule:
    name: str
    window_classes: tuple[str, ...]
    notification_names: tuple[str, ...]
    color: RGBColor


def parse_hex_color(value: str) -> RGBColor:
    if not isinstance(value, str) or re.fullmatch(r"#[0-9a-fA-F]{6}", value) is None:
        raise ValueError("color must use #RRGGBB")
    return RGBColor(*(int(value[index:index + 2], 16) for index in (1, 3, 5)))


def _matcher_values(entry: dict, key: str) -> tuple[str, ...]:
    values = entry.get(key, [])
    if not isinstance(values, list) or any(
        not isinstance(value, str) or not value for value in values
    ):
        raise ValueError(f"{key} must be a list of non-empty strings")
    return tuple(values)


def load_application_rules(path: Path | None = None) -> list[ApplicationRule]:
    try:
        payload = json.loads((path or CONFIG_PATH).read_text(encoding="utf-8"))
        entries = payload["applications"]
        if not isinstance(payload, dict) or not isinstance(entries, list):
            raise ValueError("root must contain an applications list")
    except (OSError, json.JSONDecodeError, TypeError, ValueError, KeyError) as error:
        print(f"could not load application rules: {error}", flush=True)
        return []

    rules = []
    for entry in entries:
        try:
            if not isinstance(entry, dict):
                raise TypeError("application entry must be an object")
            name = entry["name"]
            if not isinstance(name, str) or not name:
                raise ValueError("name must be a non-empty string")
            window_classes = _matcher_values(entry, "windowClasses")
            notification_names = _matcher_values(entry, "notificationNames")
            if not window_classes and not notification_names:
                raise ValueError("application needs at least one matcher")
            rules.append(ApplicationRule(
                name=name,
                window_classes=window_classes,
                notification_names=notification_names,
                color=parse_hex_color(entry["color"]),
            ))
        except (TypeError, ValueError, KeyError) as error:
            print(f"skipping invalid application rule: {error}", flush=True)
    return rules


def match_rule(
    rules: list[ApplicationRule], name: str, field: str
) -> ApplicationRule | None:
    lowered_name = name.lower()
    for rule in rules:
        if any(matcher.lower() in lowered_name for matcher in getattr(rule, field)):
            return rule
    return None


def palette_for(base: RGBColor) -> list[RGBColor]:
    """Distinct color per LED area, derived from the app base color."""
    dim = RGBColor(base.red // 4, base.green // 4, base.blue // 4)
    white = RGBColor(255, 255, 255)
    return [base, white, dim, base, white]


def profile_path() -> str | None:
    config_dir = os.path.join(
        os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "OpenRGB"
    )
    preferred = os.path.join(config_dir, f"{socket.gethostname()}.orp")
    if os.path.isfile(preferred):
        return preferred
    candidates = sorted(glob.glob(os.path.join(config_dir, "*.orp")))
    return candidates[0] if candidates else None


def request_rescan():
    # openrgb-python currently negotiates SDK v4. Rescan was added in v5.
    # Use a separate connection so the v4 client can still decode its devices.
    with socket.create_connection(SDK_ADDRESS, timeout=1) as connection:
        connection.sendall(SDK_HEADER.pack(b"ORGB", 0, 40, 4) + struct.pack("<I", 5))
        with connection.makefile("rb") as reply:
            header = reply.read(SDK_HEADER.size)
            version = reply.read(4) if header == SDK_HEADER.pack(b"ORGB", 0, 40, 4) else b""
        if len(version) != 4 or struct.unpack("<I", version)[0] < 5:
            raise ConnectionError("OpenRGB SDK server does not support rescanning")
        connection.sendall(SDK_HEADER.pack(b"ORGB", 0, 140, 0))


class G213Notifier:
    def __init__(self, rules: list[ApplicationRule] | None = None, lighting=None):
        self.rules = load_application_rules() if rules is None else rules
        self.client = None
        self.device = None
        self.keyboard_paths = ()
        self.keyboard_seen = False
        self.needs_rescan = False
        self.rescan_requested = False
        self.ambient_color = None  # None -> base profile
        self.lighting = lighting
        self._focus_applied = False
        self.lock = threading.Lock()  # serializes all writes to the device

    def disconnect(self):
        if self.client is not None:
            self.client.disconnect()
        self.client = None
        self.device = None

    def sync_keyboard(self, paths):
        if paths != self.keyboard_paths:
            self.disconnect()
            self.keyboard_paths = paths
            # The SDK may still list a controller from the previous USB connection.
            self.needs_rescan = self.keyboard_seen
            self.rescan_requested = False
            self.keyboard_seen = self.keyboard_seen or bool(paths)
        if not paths or self.device is not None:
            return
        try:
            if self.needs_rescan:
                request_rescan()
                self.needs_rescan = False
                self.rescan_requested = True
                return
            self.client = OpenRGBClient(name="lg213-notify")
            self.device = next(
                (d for d in self.client.devices if d is not None and d.name == "Logitech G213" and len(d.leds) == 5),
                None,
            )
            if self.device is None and not self.rescan_requested:
                request_rescan()
                self.rescan_requested = True
            if self.device is not None:
                print(f"connected: {self.device.name} ({len(self.device.leds)} leds)", flush=True)
        except OSError as error:
            print(f"could not connect to OpenRGB: {error}", flush=True)
        finally:
            if self.device is None:
                self.disconnect()

    def watch_keyboard(self):
        print(f"waiting for USB {DEVICE_NAME}", flush=True)
        next_scan = 0
        while True:
            now = time.monotonic()
            with self.lock:
                if now >= next_scan:
                    paths = tuple(sorted(USB_HID_DEVICES.glob("0003:046D:C336.*")))
                    self.sync_keyboard(paths)
                    next_scan = now + SERVER_RETRY_SECONDS
                if self.lighting is not None:
                    try:
                        self.lighting.tick(self)
                    except OSError as error:
                        print(f"G213 frame interrupted ({error})", flush=True)
                        self.disconnect()
            if self.lighting is not None and self.device is not None:
                time.sleep(AMBIENT_WRITE_RETRY_SECONDS)
            else:
                time.sleep(SERVER_RETRY_SECONDS)

    def ensure_direct(self):
        try:
            if self.device.active_mode is None or self.device.modes[self.device.active_mode].name.lower() != "direct":
                self.device.set_mode("direct")
        except Exception:
            # Fall back to setting it unconditionally; harmless if already direct.
            try:
                self.device.set_mode("direct")
            except Exception as e:
                print(f"could not force direct mode: {e}", flush=True)

    def _set(self, colors):
        self.check_keyboard()
        self.device.set_colors(colors, fast=True)

    def check_keyboard(self):
        if self.keyboard_paths and not any(path.exists() for path in self.keyboard_paths):
            raise ConnectionError(f"{DEVICE_NAME} was disconnected")

    def restore_base(self):
        """Reload the saved profile — the only trustworthy 'undo'."""
        path = profile_path()
        if path:
            subprocess.run(
                ["openrgb", "-p", path],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
        else:
            self._set([OFF] * len(self.device.leds))

    def _set_uniform_ambient(self, color: RGBColor) -> None:
        """Retry a uniform frame because G213 applies five HID writes separately."""
        self.ensure_direct()
        frame = [color] * len(self.device.leds)
        for attempt in range(AMBIENT_WRITE_ATTEMPTS):
            self._set(frame)
            if attempt + 1 < AMBIENT_WRITE_ATTEMPTS:
                time.sleep(AMBIENT_WRITE_RETRY_SECONDS)

    def apply_ambient(self):
        with self.lock:
            if self.lighting is not None:
                self.lighting.last_frame = ()
                return
            if self.device is None:
                return
            try:
                self.check_keyboard()
                if self.ambient_color is not None:
                    self._set_uniform_ambient(self.ambient_color)
                else:
                    self.restore_base()
            except OSError as error:
                print(f"RGB effect interrupted: {error}", flush=True)
                self.disconnect()

    # --- notification layer -------------------------------------------------

    def blink(self, base: RGBColor):
        # One effect at a time; a notification during an effect is dropped.
        if not self.lock.acquire(blocking=False):
            return
        try:
            if self.device is None or (self.lighting is not None and self.lighting.idle):
                return
            self.check_keyboard()
            self.ensure_direct()
            palette = palette_for(base)
            n = len(self.device.leds)
            on = [palette[i % len(palette)] for i in range(n)]
            off = [OFF] * n
            for frame in range(int(EFFECT_SECONDS / FRAME_SECONDS)):
                self._set(on if frame % 2 == 0 else off)
                time.sleep(FRAME_SECONDS)
        except OSError as error:
            print(f"RGB effect interrupted: {error}", flush=True)
            self.disconnect()
            return
        finally:
            self.lock.release()
        # Land on whatever ambient is current *now* (focus may have changed
        # mid-effect), not on a stale snapshot.
        self.apply_ambient()

    def on_notification(self, app_name: str):
        rule = match_rule(self.rules, app_name, "notification_names")
        if rule is not None:
            print(f"notification from {app_name!r}", flush=True)
            threading.Thread(
                target=self.blink, args=(rule.color,), daemon=True
            ).start()

    def listen_notifications(self):
        """Follow org.freedesktop.Notifications Notify calls on the session bus."""
        cmd = [
            "dbus-monitor",
            "type='method_call',interface='org.freedesktop.Notifications',member='Notify'",
        ]
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True)
        expecting_app = False
        for line in proc.stdout:
            if "member=Notify" in line:
                expecting_app = True  # next string argument is app_name
                continue
            if expecting_app:
                m = re.search(r'string "(.*)"', line)
                if m:
                    expecting_app = False
                    self.on_notification(m.group(1))
        raise RuntimeError("dbus-monitor exited")

    # --- focus layer --------------------------------------------------------

    def on_focus(self, window_class: str):
        rule = match_rule(self.rules, window_class, "window_classes")
        color = rule.color if rule is not None else None
        if not self._focus_applied or color != self.ambient_color:
            self.ambient_color = color
            self._focus_applied = True
            label = window_class if color else "base profile"
            print(f"ambient -> {label}", flush=True)
            self.apply_ambient()

    def hypr_socket_path(self) -> str | None:
        runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
        sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
        if sig:
            path = f"{runtime}/hypr/{sig}/.socket2.sock"
            return path if os.path.exists(path) else None
        # systemd user services don't inherit the signature; pick newest socket
        candidates = glob.glob(f"{runtime}/hypr/*/.socket2.sock")
        return max(candidates, key=os.path.getmtime) if candidates else None

    def listen_focus(self):
        """Follow activewindow events from Hyprland's event socket."""
        while True:
            path = self.hypr_socket_path()
            if not path:
                time.sleep(30)
                continue
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                    s.connect(path)
                    buf = b""
                    while True:
                        chunk = s.recv(4096)
                        if not chunk:
                            break
                        buf += chunk
                        while b"\n" in buf:
                            line, buf = buf.split(b"\n", 1)
                            text = line.decode(errors="replace")
                            if text.startswith("activewindow>>"):
                                window_class = text.split(">>", 1)[1].split(",", 1)[0]
                                self.on_focus(window_class)
            except OSError:
                pass
            time.sleep(SERVER_RETRY_SECONDS)  # hyprland restarted; re-resolve socket


def main():
    data = os.environ.get("G213_RGB_DATA")
    lighting = None
    if data:
        from g213_lighting import G213Lighting
        from wonder import PREVIEW_SIGNALS

        lighting = G213Lighting(Path(data))
        for signum in PREVIEW_SIGNALS:
            signal.signal(signum, lighting.request_preview)
    notifier = G213Notifier(lighting=lighting)
    if lighting is not None:
        notifier.watch_keyboard()
        return
    threading.Thread(target=notifier.watch_keyboard, daemon=True).start()
    threading.Thread(target=notifier.listen_focus, daemon=True).start()
    notifier.listen_notifications()


if __name__ == "__main__":
    main()
