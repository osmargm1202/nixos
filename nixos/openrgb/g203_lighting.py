"""Apply desktop colors and timed RGB effects to a G203 LIGHTSYNC."""

from collections import deque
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
from wonder_effects import KEY_POSITIONS


MODELS = ("G203 LIGHTSYNC Gaming Mouse", "Logitech G203 Lightsync")
USB_HID = Path("/sys/bus/hid/devices")
SDK_ADDRESS = ("127.0.0.1", 6742)
SDK_HEADER = struct.Struct("<4sIII")
ANCHORS = tuple(KEY_POSITIONS[name][2] for name in ("2", "8", "enter"))
DARK = pixels_for("#000000", 0)
PREVIEWS = {
    signal.SIGUSR1: "full rainbow",
    signal.SIGUSR2: "short rainbow",
    signal.SIGRTMIN: "inverted fade",
}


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


def native_wave(device):
    # Prefer a controller that advertises a usable factory speed.
    for mode in device.modes:
        if mode.name in ("Color Wave", "Wave"):
            if mode.speed is None or mode.speed_min <= mode.speed <= mode.speed_max:
                return mode.name
    return None


class MouseLighting:
    def __init__(self, data):
        self.profile = SolidRGBProfile(data / "wonder-profiles.json", "G203")
        self.effects = load_effects(data / "g203-effects.json")
        self.client = self.device = self.mode = self.wave_mode = None
        self.previous = None
        self.original_mode = self.original_colors = None
        self.output_mode = None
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

    def disconnect(self):
        if self.client is not None:
            self.client.disconnect()
        self.client = self.device = self.mode = self.wave_mode = self.previous = None
        self.output_mode = None

    def sync(self, now, wall_now):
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
        self.wave_mode = native_wave(self.device)
        self.effects.reset(now, wall_now=wall_now)
        print(f"G203 connected ({self.mode}, {len(self.device.leds)} LEDs, wave: {self.wave_mode or 'software'})", flush=True)

    def render(self, now, preview, wall_now):
        idle = self.idle_marker is not None and self.idle_marker.is_file()
        if self.idle != idle:
            self.idle = idle
            self.effects.reset(now, wall_now=wall_now)
        if idle:
            return self.mode, mouse_colors(DARK)
        if self.refresh is not None and self.refresh.done():
            self.color = self.refresh.result()
            self.refresh = None
        if self.refresh is None and now >= self.next_focus:
            self.refresh = self.worker.submit(self.profile.refresh, now)
            self.next_focus = now + FOCUS_PERIOD
        base = pixels_for(self.color, now) if self.color is not None else None
        if preview:
            supported = self.mode == "Direct" or (self.wave_mode is not None and preview != "inverted fade")
            if supported and self.effects.preview(preview, now):
                print(f"G203 preview started ({preview})", flush=True)
        self.effects.update_periodic(now, wall_now=wall_now)
        if self.wave_mode is not None and self.effects.active is not None:
            effect, _ = self.effects.active
            if effect.name == "rainbowSweep":
                return self.wave_mode, None
        pixels = self.effects.render(base, DARK, now, wall_now=wall_now) if self.mode == "Direct" else base
        return (self.mode, mouse_colors(pixels)) if pixels is not None else (None, None)

    def tick(self, now, preview, *, wall_now=None):
        if wall_now is None:
            wall_now = time.time()
        self.sync(now, wall_now)
        if self.device is None:
            return
        mode, frame = self.render(now, preview, wall_now)
        if mode == self.output_mode and frame == self.previous:
            return
        if mode is None:
            self.restore()
            return
        if mode != self.output_mode:
            self.device.set_mode(mode, save=False)
            self.output_mode = mode
            print(f"G203 mode: {mode}", flush=True)
        if frame is not None:
            self.device.set_colors(list(frame if mode == "Direct" else frame[:1]), fast=True)
        self.previous = frame

    def restore(self):
        if self.output_mode is None or self.device is None:
            return
        if self.original_mode is not None:
            self.device.set_mode(self.original_mode, save=False)
            if self.original_colors and self.original_mode in ("Direct", "Static"):
                colors = self.original_colors if self.original_mode == "Direct" else self.original_colors[:1]
                self.device.set_colors(list(colors), fast=True)
        self.output_mode = self.previous = None


def main():
    lighting = MouseLighting(Path(sys.argv[1]))
    stopping = False
    previews = deque(maxlen=1)

    def stop(_signum, _frame):
        nonlocal stopping
        stopping = True

    def preview_effect(signum, _frame):
        previews.append(PREVIEWS[signum])

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    for signum in PREVIEWS:
        signal.signal(signum, preview_effect)
    try:
        while not stopping:
            try:
                lighting.tick(time.monotonic(), previews.popleft() if previews else None)
            except OSError as error:
                print(f"G203 OpenRGB connection interrupted ({error})", flush=True)
                lighting.disconnect()
                lighting.next_scan = time.monotonic() + 3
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
