"""Project the desktop lighting and effects onto the G213's five RGB areas."""

from collections import deque
from concurrent.futures import ThreadPoolExecutor
import time

from openrgb.utils import RGBColor

from solid_rgb_profile import SolidRGBProfile
from wonder import FOCUS_PERIOD, PREVIEW_SIGNALS, hyprland_idle_marker, load_effects, pixels_for
from wonder_effects import Effects, KEY_POSITIONS


ANCHORS = tuple(KEY_POSITIONS[key] for key in ("q", "5", "8", "semicolon", "up"))
DARK = pixels_for("#000000", 0)


def zones_from(frame):
    return tuple(RGBColor(*frame[offset:offset + 3]) for _, _, offset in ANCHORS)


def load_g213_effects(source):
    shared = load_effects(source)
    return Effects(periodic=[
        effect for effect in shared.periodic
        if effect.name == "invertFade" or (effect.name == "rainbowSweep" and effect.width == 1)
    ])


class G213Lighting:
    def __init__(self, data):
        self.profile = SolidRGBProfile(data / "wonder-profiles.json", "G213")
        self.effects = load_g213_effects(data / "wonder-effects.json")
        self.worker = ThreadPoolExecutor(max_workers=1)
        self.refresh = None
        self.next_focus = 0
        self.base = None
        self.device = None
        self.last_frame = None
        self.writes_remaining = 0
        self.previews = deque(maxlen=1)
        self.confirmed = set()
        self.idle_marker = hyprland_idle_marker()
        self.idle = False

    def request_preview(self, signum, _frame):
        self.previews.append(PREVIEW_SIGNALS[signum])

    def attach(self, notifier, now, wall_now):
        self.device = notifier.device
        self.last_frame = None
        self.confirmed.clear()
        self.effects.reset(now, wall_now=wall_now)

    def tick(self, notifier):
        now = time.monotonic()
        wall_now = time.time()
        if self.device is not notifier.device:
            self.attach(notifier, now, wall_now)
        preview = self.previews.popleft() if self.previews else None
        if self.device is None:
            return
        idle = self.idle_marker is not None and self.idle_marker.is_file()
        if self.idle != idle:
            self.idle = idle
            self.effects.reset(now, wall_now=wall_now)
            self.next_focus = now
        if idle:
            self.write_frame(notifier, zones_from(DARK))
            return
        if preview is not None:
            status = "started" if self.effects.preview(preview, now) else "unavailable"
            print(f"G213 preview {status} ({preview})", flush=True)
        if self.refresh is not None and self.refresh.done():
            self.base = self.refresh.result()
            self.refresh = None
        if self.refresh is None and now >= self.next_focus:
            self.refresh = self.worker.submit(self.profile.refresh, now)
            self.next_focus = now + FOCUS_PERIOD
        base = pixels_for(self.base, now) if self.base is not None else None
        pixels = self.effects.render(base, DARK, now, wall_now=wall_now)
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
