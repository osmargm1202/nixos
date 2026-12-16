"""Compose transient effects over the Wonder's application or wallpaper frame."""

import colorsys
from dataclasses import dataclass
import json
import math
import os
from pathlib import Path
import random
import struct

from wonder_layout import KEYS, LEFT, WIDTH


# Linux input-event-codes.h. The first block is the standard typing section
# (codes 1–58), with "-" marking the unused numeric keypad asterisk.
KEY_NAMES = dict(enumerate(
    """esc 1 2 3 4 5 6 7 8 9 0 minus equals backspace tab
    q w e r t y u i o p left_bracket right_bracket enter left_ctrl
    a s d f g h j k l semicolon apostrophe ~ left_shift backslash
    z x c v b n m comma period slash right_shift - left_alt space capslock""".split(), 1,
))
KEY_NAMES.update({59 + index: f"f{index + 1}" for index in range(10)})
KEY_NAMES.update({
    87: "f11", 88: "f12", 97: "right_ctrl", 100: "right_alt", 102: "home",
    103: "up", 104: "page_up", 105: "left", 106: "right", 108: "down",
    109: "page_down", 111: "del", 125: "left_win", 0x1D0: "fn",
})
POSITIONS = {
    name: (index * 4 + 1, (left + width / 2 - LEFT) / WIDTH, top)
    for name, index, left, top, width, _ in KEYS
}
ROW_TOPS = (18, 67, 106, 145, 184, 223)
ROWS = {top: [] for top in ROW_TOPS}
KEY_POSITIONS = {}
for name, (offset, x, top) in POSITIONS.items():
    row = min(ROW_TOPS, key=lambda row_top: abs(top - row_top))
    ROWS[row].append((offset, x))
    KEY_POSITIONS[name] = (row, x, offset)

INPUT_EVENT = struct.Struct("@llHHi")
EV_SYN, EV_KEY = 0, 1
SYN_REPORT, SYN_DROPPED = 0, 3
DEFAULT_BURST_SPEED = 0.8  # keyboard widths per second
DEFAULT_KEY_HOLD = 0.35
DEFAULT_KEY_FADE = 1.4
BURST_WIDTH = 0.22
DEFAULT_SWEEP_WIDTH = 0.42
MAX_SYNC_DELAY = 0.35
MARQUEE_COLUMNS = 17
MARQUEE_LETTER_GAP = "000"
MARQUEE_BACKGROUND = bytes((20, 20, 20))
MARQUEE_GLYPHS = {
    "A": "010 101 111 101 101", "B": "110 101 110 101 110",
    "C": "011 100 100 100 011", "D": "110 101 101 101 110",
    "E": "111 100 110 100 111", "F": "111 100 110 100 100",
    "G": "111 100 101 101 111", "H": "101 101 111 101 101",
    "I": "111 010 010 010 111", "J": "001 001 001 101 010",
    "K": "101 101 110 101 101", "L": "100 100 100 100 111",
    "M": "10001 11011 10101 10001 10001", "N": "1001 1101 1011 1001 1001",
    "O": "111 101 101 101 111", "P": "110 101 110 100 100",
    "Q": "111 101 101 111 001", "R": "110 101 110 101 101",
    "S": "011 100 010 001 110", "T": "111 010 010 010 010",
    "U": "101 101 101 101 111", "V": "101 101 101 101 010",
    "W": "10001 10001 10101 11011 10001", "X": "101 101 010 101 101",
    "Y": "101 101 010 010 010", "Z": "111 001 010 100 111",
    " ": "00 00 00 00 00",
}
ORGM_GLYPHS = {
    "O": "111 101 111",
    "R": "1110 1100 1010",
    "G": "1110 1011 1111",
    "M": "11011 10101 10001",
}


def key_input_node(hidraw):
    # Match the keyboard interface of the exact USB device used for lighting.
    usb = (Path("/sys/class/hidraw") / hidraw.name / "device").resolve(strict=True).parents[1]
    interface = next(usb.glob(f"{usb.name}:*.0"), None)
    if interface is not None:
        event = next(interface.glob("*/input/input*/event*"), None)
        if event is not None:
            return Path("/dev/input") / event.name
    raise FileNotFoundError("keyboard input interface unavailable")


class KeyInput:
    def __init__(self, hidraw):
        self.node = key_input_node(hidraw)
        self.fd = os.open(self.node, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        self.dropped = False

    def close(self):
        os.close(self.fd)

    def presses(self):
        # Use only press edges. No key state or typed text is kept.
        try:
            data = os.read(self.fd, INPUT_EVENT.size * 256)
        except BlockingIOError:
            return
        if not data:
            raise OSError("keyboard input disconnected")
        for _, _, event_type, code, value in INPUT_EVENT.iter_unpack(data):
            if (event_type, code) == (EV_SYN, SYN_DROPPED):
                self.dropped = True
            elif self.dropped:
                if (event_type, code) == (EV_SYN, SYN_REPORT):
                    self.dropped = False
            elif event_type == EV_KEY and value == 1:
                position = KEY_POSITIONS.get(KEY_NAMES.get(code))
                if position is not None:
                    yield position


def blend(frame, offset, hue, alpha):
    rgb = (part * 255 for part in colorsys.hsv_to_rgb(hue % 1, 1, 1))
    mix_rgb(frame, offset, rgb, alpha)


def mix_rgb(frame, offset, rgb, alpha):
    for channel, color in enumerate(rgb, offset):
        frame[channel] = round(frame[channel] * (1 - alpha) + color * alpha)


def rainbow_sweep(frame, progress, effect):
    width = effect.width
    front = progress * (1 + width)
    for offset, x, _ in POSITIONS.values():
        phase = (front - x) / width
        if 0 <= phase < 1:
            blend(frame, offset, phase, min(1, phase * 8, (1 - phase) * 4))


def marquee_bitmap(text):
    if not isinstance(text, str) or not text.strip() or any(char not in MARQUEE_GLYPHS for char in text):
        raise ValueError("scrollText needs uppercase letters A–Z and spaces")
    font = ORGM_GLYPHS if text == "ORGM" else MARQUEE_GLYPHS
    glyphs = [font[char].split() for char in text]
    return tuple(tuple(map(int, MARQUEE_LETTER_GAP.join(row))) for row in zip(*glyphs))


def scroll_text(frame, progress, effect):
    text_width = len(effect.bitmap[0])
    # Move the letters from beyond the right edge to beyond the left edge.
    left = MARQUEE_COLUMNS + 0.5 - progress * (MARQUEE_COLUMNS + text_width + 1)
    for offset, _, _ in POSITIONS.values():
        frame[offset:offset + 3] = MARQUEE_BACKGROUND
    # The spacebar row has too few switches to draw a line of text.
    text_rows = ROW_TOPS[:-1]
    top_margin = (len(text_rows) - len(effect.bitmap)) // 2
    for row, top in zip(effect.bitmap, text_rows[top_margin:]):
        for offset, x in ROWS[top]:
            cell = x * MARQUEE_COLUMNS - left - 0.5
            before = math.floor(cell)
            fraction = cell - before
            previous = row[before] if 0 <= before < text_width else 0
            next_cell = row[before + 1] if -1 <= before < text_width - 1 else 0
            opacity = previous * (1 - fraction) + next_cell * fraction
            if opacity:
                mix_rgb(frame, offset, effect.rgb, opacity ** 2)


def fade_strength(progress):
    ramp = 1 - abs(2 * progress - 1)
    return ramp ** 2 * (3 - 2 * ramp)


def invert_fade(frame, progress, _effect):
    alpha = fade_strength(progress)
    for offset in range(1, len(frame), 4):
        color = (255 - channel for channel in frame[offset:offset + 3])
        mix_rgb(frame, offset, color, alpha)


def shortcut_fade(frame, progress, _effect, key_colors=None):
    if not key_colors:
        return
    alpha = fade_strength(progress)
    for offset, _, _ in POSITIONS.values():
        mix_rgb(frame, offset, key_colors.get(offset, (64, 64, 64)), alpha)


TIMED_EFFECTS = {
    "rainbowSweep": rainbow_sweep,
    "scrollText": scroll_text,
    "invertFade": invert_fade,
    "shortcutFade": shortcut_fade,
}


@dataclass
class TimedEffect:
    name: str
    interval: float
    duration: float
    width: float = DEFAULT_SWEEP_WIDTH
    priority: int = 0
    start_after: float | None = None
    bitmap: tuple = ()
    rgb: bytes = b""
    due: float = 0

    def advance(self, now):
        # Stay aligned to the scheduled slots even when rendering starts late.
        self.due += self.interval
        if self.due <= now:
            self.due = now + self.interval - (now - self.due) % self.interval


def positive_number(value, setting):
    if type(value) not in (int, float) or not math.isfinite(value) or value <= 0:
        raise ValueError(f"{setting} must be a positive finite number")
    return value


class Effects:
    def __init__(
        self, on_key_press=False, periodic=(), *, key_press_effect="fade",
        key_press_hold=DEFAULT_KEY_HOLD, key_press_fade=DEFAULT_KEY_FADE,
        key_press_speed=DEFAULT_BURST_SPEED,
    ):
        self.on_key_press = on_key_press
        self.key_press_effect = key_press_effect
        self.key_press_hold = key_press_hold
        self.key_press_fade = key_press_fade
        self.key_press_speed = key_press_speed
        self.periodic = periodic
        self.active = None
        self.pressed = {}

    @classmethod
    def load(cls, source):
        config = json.loads(source.read_text())
        on_key_press = config["onKeyPress"]
        entries = config["periodic"]
        if not isinstance(on_key_press, bool) or not isinstance(entries, list):
            raise ValueError("expected a boolean onKeyPress and an array of periodic effects")
        key_effect = config.get("keyPressEffect", "fade")
        if key_effect not in ("fade", "burst"):
            raise ValueError(f"unknown key press effect {key_effect!r}")
        hold = positive_number(config.get("keyPressHoldSeconds", DEFAULT_KEY_HOLD), "keyPressHoldSeconds")
        fade = positive_number(config.get("keyPressFadeSeconds", DEFAULT_KEY_FADE), "keyPressFadeSeconds")
        speed = positive_number(config.get("keyPressSpeed", DEFAULT_BURST_SPEED), "keyPressSpeed")
        periodic = []
        for entry in entries:
            name = entry["effect"]
            if name not in TIMED_EFFECTS:
                raise ValueError(f"unknown periodic effect {name!r}")
            width = positive_number(entry.get("width", DEFAULT_SWEEP_WIDTH), "width")
            if width > 1:
                raise ValueError("width must be at most 1")
            priority = entry.get("priority", 0)
            if type(priority) is not int:
                raise ValueError("priority must be an integer")
            interval = positive_number(entry["intervalSeconds"], "intervalSeconds")
            start_after = positive_number(entry.get("startAfterSeconds", interval), "startAfterSeconds")
            bitmap = ()
            rgb = b""
            if name == "scrollText":
                bitmap = marquee_bitmap(entry["text"])
                color = entry["color"]
                if not isinstance(color, str) or len(color) != 7 or not color.startswith("#"):
                    raise ValueError("scrollText color must be #RRGGBB")
                rgb = bytes.fromhex(color[1:])
                if len(rgb) != 3:
                    raise ValueError("scrollText color must be #RRGGBB")
            periodic.append(TimedEffect(
                name,
                interval,
                positive_number(entry["durationSeconds"], "durationSeconds"),
                width=width, priority=priority, start_after=start_after, bitmap=bitmap, rgb=rgb,
            ))
        return cls(
            on_key_press, periodic, key_press_effect=key_effect,
            key_press_hold=hold, key_press_fade=fade, key_press_speed=speed,
        )

    def reset(self, now, *, wall_now=None):
        self.active = None
        self.pressed.clear()
        for effect in self.periodic:
            phase = effect.interval if effect.start_after is None else effect.start_after
            if wall_now is None:
                effect.due = now + phase
            else:
                effect.due = phase + math.ceil((wall_now - phase) / effect.interval) * effect.interval

    def press(self, position, now):
        # Keep only the newest effect from a given switch, bounded by the layout.
        if self.key_press_effect == "fade":
            hue = random.random()
            duration = self.key_press_hold + self.key_press_fade
        else:
            row, origin, _ = position
            travel = max(abs(x - origin) for _, x in ROWS[row])
            hue = None
            duration = (travel + BURST_WIDTH) / self.key_press_speed
        self.pressed.pop(position, None)
        self.pressed[position] = (now, now + duration, hue)

    def preview(self, name, now):
        effect_name, full_width = {
            "inverted fade": ("invertFade", None),
            "shortcut fade": ("shortcutFade", None),
            "short rainbow": ("rainbowSweep", False),
            "full rainbow": ("rainbowSweep", True),
        }[name]
        effect = next((
            entry for entry in self.periodic
            if entry.name == effect_name and (full_width is None or (entry.width == 1) == full_width)
        ), None)
        if effect is None:
            return False
        self.active = effect, now
        return True

    def update_periodic(self, now, *, wall_now=None):
        if self.active is not None:
            effect, started = self.active
            if now < started + effect.duration:
                return
            self.active = None
        clock = now if wall_now is None else wall_now
        if wall_now is not None:
            for effect in self.periodic:
                if clock - effect.due > MAX_SYNC_DELAY:
                    # Advance past missed slots instead of playing an old effect out of sync.
                    effect.advance(clock - MAX_SYNC_DELAY)
        ready = [effect for effect in self.periodic if clock >= effect.due]
        if not ready:
            return
        first_due = min(effect.due for effect in ready)
        simultaneous = [
            effect for effect in self.periodic if math.isclose(effect.due, first_due, rel_tol=0, abs_tol=1e-6)
        ]
        effect = max(simultaneous, key=lambda effect: effect.priority)
        started = now if wall_now is None else now - (clock - effect.due)
        self.active = effect, started
        for entry in simultaneous:
            if entry is effect or entry.priority < effect.priority:
                entry.advance(clock)

    def render(self, base, fallback, now, *, shortcut_key_colors=None, wall_now=None):
        self.update_periodic(now, wall_now=wall_now)
        for position, (_, ends, _) in tuple(self.pressed.items()):
            if now >= ends:
                del self.pressed[position]
        if self.active is None and not self.pressed:
            return base

        frame = bytearray(fallback if base is None else base)
        if self.active is not None:
            effect, started = self.active
            progress = (now - started) / effect.duration
            if effect.name == "shortcutFade":
                shortcut_fade(frame, progress, effect, shortcut_key_colors)
                if shortcut_key_colors:
                    return bytes(frame)
            else:
                TIMED_EFFECTS[effect.name](frame, progress, effect)
        for (row, origin, key_offset), (started, _, hue) in self.pressed.items():
            elapsed = now - started
            if hue is not None:
                progress = max(0, (elapsed - self.key_press_hold) / self.key_press_fade)
                alpha = 1 - progress ** 2 * (3 - 2 * progress)
                blend(frame, key_offset, hue, alpha)
                continue
            front = elapsed * self.key_press_speed
            for offset, x in ROWS[row]:
                distance = abs(x - origin)
                phase = (front - distance) / BURST_WIDTH
                if 0 <= phase < 1:
                    blend(frame, offset, phase + distance, 1 - phase)
        return bytes(frame)
