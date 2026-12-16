"""Project the desktop lighting and effects onto the G213's five RGB areas."""

from collections import deque
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import time

from openrgb.utils import RGBColor

from wonder import FOCUS_PERIOD, PREVIEW_SIGNALS, app_pixels, hyprland_idle_marker, load_effects, load_profile, pixels_for
from wonder_effects import EvdevInput, KEY_NAMES, KEY_POSITIONS, POSITIONS


ANCHORS = tuple(KEY_POSITIONS[key] for key in ("q", "5", "8", "semicolon", "up"))
SAMPLES = tuple(
    tuple(offset for offset, x, _ in POSITIONS.values() if int(x * len(ANCHORS)) == area)
    for area in range(len(ANCHORS))
)
NAVIGATION = {"home", "del", "page_up", "page_down", "up", "down", "left", "right"}
NUMPAD_CODES = {55, 69, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 96, 98, 117, 121}
NAVIGATION_CODES = {70, 99, 107, 110, 119}
ZONE_KEYS = {
    code: ANCHORS[3 if name in NAVIGATION else min(2, int(KEY_POSITIONS[name][1] * 3.3))]
    for code, name in KEY_NAMES.items() if name in KEY_POSITIONS
}
ZONE_KEYS.update(dict.fromkeys(NAVIGATION_CODES, ANCHORS[3]))
ZONE_KEYS.update(dict.fromkeys(NUMPAD_CODES, ANCHORS[4]))
DARK = pixels_for("#000000", 0)


def project(frame):
    """Average each band of the base artwork, then render on its anchor."""
    result = bytearray(frame)
    for offsets, (_, _, anchor) in zip(SAMPLES, ANCHORS):
        result[anchor:anchor + 3] = bytes(
            round(sum(frame[offset + channel] for offset in offsets) / len(offsets))
            for channel in range(3)
        )
    return bytes(result)


def zones_from(frame):
    return tuple(RGBColor(*frame[offset:offset + 3]) for _, _, offset in ANCHORS)


def input_node(paths):
    for hid in paths:
        try:
            interface = hid.resolve(strict=True).parent
            if (interface / "bInterfaceNumber").read_text().strip() == "00":
                event = next(hid.glob("input/input*/event*"), None)
                if event is not None:
                    return Path("/dev/input") / event.name
        except OSError:
            continue
    return None


class G213Lighting:
    def __init__(self, data):
        self.profile = load_profile(data / "wonder-profiles.json")
        self.effects = load_effects(data / "wonder-effects.json")
        self.worker = ThreadPoolExecutor(max_workers=1)
        self.refresh = None
        self.next_focus = 0
        self.base = (None, None, None)
        self.device = None
        self.reader = None
        self.next_input = 0
        self.last_frame = None
        self.writes_remaining = 0
        self.previews = deque(maxlen=1)
        self.confirmed = set()
        self.idle_marker = hyprland_idle_marker()
        self.idle = False

    def request_preview(self, signum, _frame):
        self.previews.append(PREVIEW_SIGNALS[signum])

    def attach(self, notifier, now):
        if self.reader is not None:
            self.reader.close()
            self.reader = None
        self.device = notifier.device
        self.last_frame = None
        self.next_input = now
        self.confirmed.clear()
        self.effects.reset(now)

    def tick(self, notifier):
        now = time.monotonic()
        if self.device is not notifier.device:
            self.attach(notifier, now)
        preview = self.previews.popleft() if self.previews else None
        if self.device is None:
            return
        idle = self.idle_marker is not None and self.idle_marker.is_file()
        if self.idle != idle:
            self.idle = idle
            self.effects.reset(now)
            self.next_focus = self.next_input = now
            if self.reader is not None:
                self.reader.close()
                self.reader = None
        if idle:
            self.write_frame(notifier, zones_from(DARK))
            return
        if preview is not None and self.effects.preview(preview, now):
            print(f"G213 preview started ({preview})", flush=True)
        if self.effects.on_key_press and self.reader is None and now >= self.next_input:
            self.next_input = now + 2
            node = input_node(notifier.keyboard_paths)
            if node is not None:
                try:
                    self.reader = EvdevInput(node, ZONE_KEYS)
                    print(f"G213 key effects ready ({node})", flush=True)
                except OSError as error:
                    print(f"G213 input unavailable ({error})", flush=True)
        if self.reader is not None:
            try:
                for position in self.reader.presses():
                    self.effects.press(position, now)
            except OSError:
                self.reader.close()
                self.reader = None
        if self.refresh is not None and self.refresh.done():
            self.base = self.refresh.result()
            self.refresh = None
        if self.refresh is None and now >= self.next_focus:
            self.refresh = self.worker.submit(self.profile.refresh, now, False)
            self.next_focus = now + FOCUS_PERIOD
        color, art, wallpaper = self.base
        base = app_pixels(color, art, now) if color else wallpaper
        pixels = self.effects.render(project(base) if base is not None else None, DARK, now)
        if pixels is None:
            if self.last_frame is not None:
                notifier.restore_base()
                self.last_frame = None
            return
        self.write_frame(notifier, zones_from(pixels))

    def write_frame(self, notifier, frame):
        if not self.last_frame:
            notifier.ensure_direct()
        if frame != self.last_frame:
            # Repeat a settled frame because the SDK writes the five zones separately.
            self.last_frame = frame
            self.writes_remaining = 4
        if self.writes_remaining:
            notifier._set(list(frame))
            self.writes_remaining -= 1
            if self.effects.active is not None:
                effect, _ = self.effects.active
                variant = effect.name, effect.width
                if variant not in self.confirmed:
                    self.confirmed.add(variant)
                    print(f"G213 five-zone frame sent ({effect.name}, width {effect.width:g})", flush=True)
