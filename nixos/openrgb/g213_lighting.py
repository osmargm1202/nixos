"""Project the desktop lighting and effects onto the G213's five RGB areas."""

from collections import deque
import colorsys
from concurrent.futures import ThreadPoolExecutor
import time

from openrgb.utils import RGBColor

from wonder import (
    FOCUS_PERIOD, PREVIEW_SIGNALS, RGB_LITERAL, WALLPAPER_PERIOD, app_color, focused_app,
    hyprland_idle_marker, load_effects, load_profile_config, pixels_for,
)
from wonder_effects import Effects, KEY_POSITIONS
from wonder_wallpaper import current_wallpaper, wallpaper_raster


ANCHORS = tuple(KEY_POSITIONS[key] for key in ("q", "5", "8", "semicolon", "up"))
DARK = pixels_for("#000000", 0)


def zones_from(frame):
    return tuple(RGBColor(*frame[offset:offset + 3]) for _, _, offset in ANCHORS)


def dominant_color(raster):
    """Pick a well-represented bright hue while limiting dark and gray pixels."""
    groups = {}
    for red, green, blue in zip(raster[::3], raster[1::3], raster[2::3]):
        hue, saturation, value = colorsys.rgb_to_hsv(red, green, blue)
        if value == 0:
            continue
        neutral = saturation < 0.18
        group = -1 if neutral else round(hue * 12) % 12
        weight = value ** 2 * (0.4 if neutral else 1 + saturation)
        score, totals = groups.setdefault(group, (0, [0, 0, 0]))
        for channel, component in enumerate((red, green, blue)):
            totals[channel] += weight * component
        groups[group] = score + weight, totals
    score, totals = max(groups.values(), key=lambda item: item[0], default=(1, (0, 0, 0)))
    return "#" + bytes(round(total / score) for total in totals).hex()


def load_g213_effects(source):
    shared = load_effects(source)
    return Effects(periodic=[
        effect for effect in shared.periodic
        if effect.name == "invertFade" or (effect.name == "rainbowSweep" and effect.width == 1)
    ])


class G213Profile:
    def __init__(self, source):
        self.rules = []
        for rule in load_profile_config(source)["applications"]:
            color = rule.get("g213Color", rule["color"])
            if color == "rainbow":
                color = "#FF7139"
            if not RGB_LITERAL.fullmatch(color):
                raise ValueError(f"Invalid G213 color for {rule['name']}")
            self.rules.append({**rule, "color": color})
        self.wallpaper = None
        self.wallpaper_color = None
        self.next_wallpaper = 0
        self.previous = None

    def refresh(self, now):
        name, color = app_color(self.rules, focused_app())
        if color is None:
            if now >= self.next_wallpaper:
                self.next_wallpaper = now + WALLPAPER_PERIOD
                candidate = current_wallpaper()
                if candidate is not None and candidate != self.wallpaper:
                    raster = wallpaper_raster(candidate)
                    if raster is not None:
                        self.wallpaper_color = dominant_color(raster)
                        self.wallpaper = candidate
            color = self.wallpaper_color
            name = self.wallpaper.path.name if self.wallpaper else "saved profile"
        if (name, color) != self.previous:
            print(f"G213 lighting: {name} ({color or 'preset'})", flush=True)
            self.previous = name, color
        return color


class G213Lighting:
    def __init__(self, data):
        self.profile = G213Profile(data / "wonder-profiles.json")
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

    def attach(self, notifier, now):
        self.device = notifier.device
        self.last_frame = None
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
        pixels = self.effects.render(base, DARK, now)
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
