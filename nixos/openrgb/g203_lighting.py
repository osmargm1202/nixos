"""Apply desktop colors and the wide rainbow to a G203 LIGHTSYNC."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import signal
import socket
import struct
import sys
import time

from openrgb import OpenRGBClient
from openrgb.utils import RGBColor

from solid_rgb_profile import SolidRGBProfile
from wonder import FOCUS_PERIOD, hyprland_idle_marker, load_effects, pixels_for
from wonder_effects import Effects, KEY_POSITIONS


MODELS = ("Logitech G203 Lightsync", "G203 LIGHTSYNC Gaming Mouse")
USB_HID = Path("/sys/bus/hid/devices")
SDK_ADDRESS = ("127.0.0.1", 6742)
SDK_HEADER = struct.Struct("<4sIII")
ANCHORS = tuple(KEY_POSITIONS[name][2] for name in ("2", "8", "enter"))
DARK = pixels_for("#000000", 0)


def request_rescan():
    # The Python client uses SDK v4, while rescanning requires v5.
    with socket.create_connection(SDK_ADDRESS, timeout=1) as connection:
        connection.sendall(SDK_HEADER.pack(b"ORGB", 0, 40, 4) + struct.pack("<I", 5))
        with connection.makefile("rb") as reply:
            header = reply.read(SDK_HEADER.size)
            version = reply.read(4) if header == SDK_HEADER.pack(b"ORGB", 0, 40, 4) else b""
        if len(version) != 4 or struct.unpack("<I", version)[0] < 5:
            raise ConnectionError("OpenRGB SDK cannot rescan devices")
        connection.sendall(SDK_HEADER.pack(b"ORGB", 0, 140, 0))


def select_mouse(devices):
    for mode in ("Direct", "Static"):
        for name in MODELS:
            device = next((
                device for device in devices
                if device is not None and device.name == name
                and (mode == "Static" or len(device.leds) == len(ANCHORS))
                and any(item.name == mode for item in device.modes)
            ), None)
            if device is not None:
                return device, mode
    return None, None


def mouse_colors(frame):
    return tuple(RGBColor(*frame[offset:offset + 3]) for offset in ANCHORS)


def load_mouse_effects(source):
    return Effects(periodic=[
        effect for effect in load_effects(source).periodic
        if effect.name == "rainbowSweep" and effect.width == 1
    ])


class MouseLighting:
    def __init__(self, data):
        self.profile = SolidRGBProfile(data / "wonder-profiles.json", "G203")
        self.effects = load_mouse_effects(data / "wonder-effects.json")
        self.client = self.device = self.mode = None
        self.previous = None
        self.original_mode = self.original_colors = None
        self.controlling = False
        self.paths = ()
        self.next_scan = 0
        self.rescan = False
        self.seen = self.needs_rescan = False
        self.worker = ThreadPoolExecutor(max_workers=1)
        self.refresh = None
        self.next_focus = 0
        self.color = None
        self.idle_marker = hyprland_idle_marker()
        self.idle = False
        self.wave_sent = False

    def disconnect(self):
        if self.client is not None:
            self.client.disconnect()
        self.client = self.device = self.mode = self.previous = None
        self.controlling = False

    def sync(self, now):
        paths = tuple(sorted(USB_HID.glob("0003:046D:C092.*")))
        if paths != self.paths:
            self.disconnect()
            self.needs_rescan = bool(paths) and self.seen
            self.seen = self.seen or bool(paths)
            self.rescan = False
            self.paths = paths
            self.next_scan = 0
        if self.device is not None or not paths or now < self.next_scan:
            return
        self.next_scan = now + 3
        if self.needs_rescan:
            request_rescan()
            self.needs_rescan = False
            self.rescan = True
            return
        self.client = OpenRGBClient(name="g203-rgb")
        self.device, self.mode = select_mouse(self.client.devices)
        if self.device is None:
            self.disconnect()
            if not self.rescan:
                request_rescan()
                self.rescan = True
            return
        active_mode = self.device.active_mode
        self.original_mode = self.device.modes[active_mode].name if active_mode is not None else None
        self.original_colors = tuple(self.device.colors)
        self.effects.reset(now)
        self.wave_sent = False
        print(f"G203 connected ({self.mode}, {len(self.device.leds)} LEDs)", flush=True)

    def render(self, now, preview):
        idle = self.idle_marker is not None and self.idle_marker.is_file()
        if self.idle != idle:
            self.idle = idle
            self.effects.reset(now)
        if idle:
            return mouse_colors(DARK)
        if self.refresh is not None and self.refresh.done():
            self.color = self.refresh.result()
            self.refresh = None
        if self.refresh is None and now >= self.next_focus:
            self.refresh = self.worker.submit(self.profile.refresh, now)
            self.next_focus = now + FOCUS_PERIOD
        base = pixels_for(self.color, now) if self.color is not None else None
        if self.mode == "Direct":
            if preview and self.effects.preview("full rainbow", now):
                print("G203 rainbow preview started", flush=True)
            pixels = self.effects.render(base, DARK, now)
        else:
            if preview:
                print("G203 rainbow preview unavailable in Static mode", flush=True)
            pixels = base
        return mouse_colors(pixels) if pixels is not None else None

    def tick(self, now, preview):
        self.sync(now)
        if self.device is None:
            return
        frame = self.render(now, preview)
        if frame != self.previous:
            if frame is not None:
                if not self.controlling:
                    self.device.set_mode(self.mode)
                    self.controlling = True
                self.device.set_colors(list(frame if self.mode == "Direct" else frame[:1]), fast=True)
                if self.effects.active is not None and not self.wave_sent:
                    print("G203 rainbow frame sent", flush=True)
                    self.wave_sent = True
            elif self.previous is not None:
                self.restore()
            self.previous = frame

    def restore(self):
        if not self.controlling or self.device is None or self.original_mode is None:
            return
        self.device.set_mode(self.original_mode)
        if self.original_colors and self.original_mode in ("Direct", "Static"):
            colors = self.original_colors if self.original_mode == "Direct" else self.original_colors[:1]
            self.device.set_colors(list(colors), fast=True)
        self.controlling = False


def main():
    lighting = MouseLighting(Path(sys.argv[1]))
    stopping = preview = False

    def stop(_signum, _frame):
        nonlocal stopping
        stopping = True

    def preview_wave(_signum, _frame):
        nonlocal preview
        preview = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGUSR1, preview_wave)
    try:
        while not stopping:
            try:
                lighting.tick(time.monotonic(), preview)
            except OSError as error:
                print(f"G203 OpenRGB connection interrupted ({error})", flush=True)
                lighting.disconnect()
                lighting.next_scan = time.monotonic() + 3
            preview = False
            time.sleep(0.075 if lighting.device is not None else 0.5)
    finally:
        try:
            lighting.restore()
        except OSError:
            pass
        finally:
            lighting.disconnect()
            lighting.worker.shutdown()


if __name__ == "__main__":
    main()
