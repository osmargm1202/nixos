from pathlib import Path
from statistics import mean
import sys
import unittest
from unittest.mock import patch


OPENRGB = Path(__file__).resolve().parents[2] / "nixos/openrgb"
sys.path.insert(0, str(OPENRGB))

from wonder import pixels_for
from wonder_effects import Effects, INPUT_EVENT, KeyInput, KEY_POSITIONS, POSITIONS, TimedEffect, marquee_bitmap


class WonderEffectsTests(unittest.TestCase):
    def setUp(self):
        self.base = pixels_for("#161616", 0)
        self.black = pixels_for("#000000", 0)
        self.effects = Effects.load(OPENRGB / "wonder-effects.json")
        self.effects.reset(0)

    def render(self, now):
        return self.effects.render(self.base, self.black, now)

    def changed_keys(self, frame):
        return {
            key for key, (offset, _, _) in POSITIONS.items()
            if frame[offset:offset + 3] != self.base[offset:offset + 3]
        }

    def test_burst_starts_at_the_switch_and_spreads_in_both_directions(self):
        self.effects = Effects(on_key_press=True, key_press_effect="burst")
        self.effects.press(KEY_POSITIONS["g"], 0)
        self.assertEqual(self.changed_keys(self.render(0)), {"g"})
        changed = self.changed_keys(self.render(0.45))
        self.assertTrue({"a", "l"} <= changed)
        self.assertTrue(all(KEY_POSITIONS[key][0] == KEY_POSITIONS["g"][0] for key in changed))
        self.assertIs(self.render(1.2), self.base)

    def test_key_press_speed_controls_how_far_the_burst_travels(self):
        self.effects = Effects(on_key_press=True, key_press_effect="burst")
        self.effects.press(KEY_POSITIONS["g"], 0)
        slow = self.changed_keys(self.render(0.2))
        self.effects = Effects(on_key_press=True, key_press_effect="burst", key_press_speed=1.6)
        self.effects.press(KEY_POSITIONS["g"], 0)
        fast = self.changed_keys(self.render(0.2))
        self.assertNotIn("a", slow)
        self.assertIn("a", fast)

    def test_default_press_holds_a_color_then_fades_only_that_key(self):
        self.assertEqual(self.effects.key_press_effect, "fade")
        with patch("wonder_effects.random.random", return_value=0):
            self.effects.press(KEY_POSITIONS["g"], 0)

        offset = POSITIONS["g"][0]
        first = self.render(0)
        self.assertEqual(self.changed_keys(first), {"g"})
        self.assertEqual(first[offset:offset + 3], bytes((255, 0, 0)))
        self.assertEqual(self.render(0.34), first)
        halfway = self.render(1.05)
        self.assertEqual(self.changed_keys(halfway), {"g"})
        self.assertEqual(halfway[offset:offset + 3], bytes((138, 11, 11)))
        self.assertIs(self.render(1.76), self.base)

    def test_repeat_press_picks_a_new_color_and_restarts_its_timer(self):
        g = KEY_POSITIONS["g"]
        with patch("wonder_effects.random.random", side_effect=[0, 1 / 3, 2 / 3]):
            self.effects.press(g, 0)
            self.effects.press(KEY_POSITIONS["h"], 0.5)
            self.effects.press(g, 1)

        frame = self.render(1.2)
        offset = POSITIONS["g"][0]
        self.assertEqual(frame[offset:offset + 3], bytes((0, 0, 255)))
        self.assertEqual(self.changed_keys(frame), {"g", "h"})
        self.assertEqual(self.changed_keys(self.render(2.3)), {"g"})
        self.assertIs(self.render(2.76), self.base)

    def test_periodic_wave_crosses_left_to_right_and_allows_a_press_over_it(self):
        self.assertIs(self.render(7.49), self.base)
        self.render(7.5)
        fronts = [
            mean(POSITIONS[key][1] for key in self.changed_keys(self.render(now)))
            for now in (8, 9.35, 10.7)
        ]
        self.assertLess(fronts[0], fronts[1])
        self.assertLess(fronts[1], fronts[2])

        sweep = self.render(10.75)
        with patch("wonder_effects.random.random", return_value=0):
            self.effects.press(KEY_POSITIONS["left"], 10.75)
        with_press = self.render(10.75)
        offset = POSITIONS["left"][0]
        self.assertEqual(with_press[offset:offset + 3], b"\xff\x00\x00")
        self.assertEqual(with_press[:offset], sweep[:offset])
        self.assertEqual(with_press[offset + 3:], sweep[offset + 3:])
        self.assertIs(self.render(13), self.base)

    def test_minute_contains_two_turns_for_each_effect(self):
        small, large, inverse, shortcuts = self.effects.periodic
        expected = (small, inverse, large, shortcuts) * 2
        for minute in (0, 60):
            for slot, effect in enumerate(expected, 1):
                due = minute + slot * 7.5
                self.assertIs(self.render(due - 0.01), self.base)
                self.assertIsNone(self.effects.active)
                # Late frames must leave the next start aligned with the cycle.
                started = due + slot * 0.01
                self.render(started)
                self.assertEqual(self.effects.active, (effect, started))
                if effect is large:
                    self.assertEqual(self.changed_keys(self.render(started + effect.duration / 2)), set(POSITIONS))
                self.assertIs(self.render(started + effect.duration + 0.01), self.base)
                self.assertIsNone(self.effects.active)

    def start_custom_text(self):
        word = TimedEffect("scrollText", 30, 6, bitmap=marquee_bitmap("ORGM"), rgb=bytes((32, 128, 255)))
        self.effects = Effects(periodic=[word])
        self.effects.reset(0)
        self.render(30)

    def test_orgm_scrolls_right_to_left_in_blue_and_restores_the_base(self):
        self.start_custom_text()
        word, started = self.effects.active
        self.assertEqual(word.name, "scrollText")
        self.assertEqual(len(word.bitmap), 3)
        self.assertEqual(word.bitmap[0], tuple(map(int, "000".join(("111", "1110", "1110", "11011")))))
        self.assertEqual(len(marquee_bitmap("HELLO")), 5)
        self.assertEqual(word.rgb, bytes((32, 128, 255)))

        positions = []
        for now in (31.2, 33, 34.8):
            frame = self.render(now)
            for offset, _, top in POSITIONS.values():
                if top not in (67, 106, 145):
                    self.assertEqual(frame[offset:offset + 3], bytes((20, 20, 20)))
            blue_keys = [
                x for offset, x, _ in POSITIONS.values()
                if frame[offset + 2] >= 128 and frame[offset + 2] > frame[offset + 1]
            ]
            positions.append(mean(blue_keys))
        self.assertGreater(positions[0], positions[1])
        self.assertGreater(positions[1], positions[2])
        self.assertIs(self.render(started + word.duration), self.base)

    def test_orgm_uses_the_same_gray_background_over_any_profile(self):
        self.start_custom_text()
        gray = bytes((20, 20, 20))
        bright_profile = pixels_for("#FF00FF", 0)
        start = self.effects.render(bright_profile, self.black, 30)
        self.assertTrue(all(start[offset:offset + 3] == gray for offset, _, _ in POSITIONS.values()))

        for now in (30.5, 33, 35.8):
            from_dark = self.render(now)
            from_bright = self.effects.render(bright_profile, self.black, now)
            for offset, _, _ in POSITIONS.values():
                self.assertEqual(from_bright[offset:offset + 3], from_dark[offset:offset + 3])
        self.assertIs(self.effects.render(bright_profile, self.black, 36), bright_profile)

    def test_inverted_fade_reaches_the_complement_in_two_seconds_then_returns(self):
        base = bytearray(pixels_for("#1234AB", 0))
        base[5:8] = bytes((0, 255, 127))
        self.base = bytes(base)
        self.assertTrue(self.effects.preview("inverted fade", 0))
        self.assertEqual(self.render(0), self.base)
        halfway = self.render(1)
        self.assertEqual(halfway[5:8], bytes((128, 128, 128)))
        inverse = self.render(2)
        for offset in range(0, len(inverse), 4):
            self.assertEqual(inverse[offset], self.base[offset])
            self.assertEqual(inverse[offset + 1:offset + 4], bytes(
                255 - value for value in self.base[offset + 1:offset + 4]
            ))
        self.assertEqual(self.render(3), halfway)
        self.assertIs(self.render(4), self.base)

    def test_manual_preview_starts_immediately_and_keeps_the_minute_schedule(self):
        small, large, inverse, shortcuts = self.effects.periodic
        for name, effect, now in (("shortcut fade", shortcuts, 0), ("inverted fade", inverse, 0.2),
                                  ("short rainbow", small, 0.4), ("full rainbow", large, 0.6)):
            self.assertTrue(self.effects.preview(name, now))
            self.assertEqual(self.effects.active, (effect, now))
        self.assertIs(self.render(7), self.base)
        self.assertEqual([effect.due for effect in self.effects.periodic], [7.5, 22.5, 15, 30])
        self.render(7.5)
        self.assertEqual(self.effects.active, (small, 7.5))
        self.assertFalse(Effects().preview("inverted fade", 0))

    def test_priority_discards_the_lower_priority_effect_in_the_same_slot(self):
        low = TimedEffect("rainbowSweep", 10, 1)
        high = TimedEffect("rainbowSweep", 30, 2, priority=1)
        self.effects = Effects(periodic=[low, high])
        self.effects.reset(0)
        for now in (10, 20, 30):
            self.render(now)
        self.assertEqual(self.effects.active, (high, 30))
        self.assertIs(self.render(32), self.base)

    def test_periodic_effects_wait_for_the_current_effect_to_finish(self):
        first = TimedEffect("rainbowSweep", 3, 2)
        second = TimedEffect("rainbowSweep", 3, 1)
        self.effects = Effects(periodic=[first, second])
        self.effects.reset(0)
        for now, expected in ((3, (first, 3)), (4.99, (first, 3)), (5, (second, 5)), (6, (first, 6))):
            self.render(now)
            self.assertEqual(self.effects.active, expected)

    def test_reset_discards_effects_and_counts_from_resume(self):
        self.effects.press(KEY_POSITIONS["g"], 10)
        self.render(10)
        self.effects.reset(11)
        self.assertIs(self.render(18.49), self.base)
        self.assertIsNone(self.effects.render(None, self.black, 18.49))
        self.render(18.5)
        self.assertIsNotNone(self.effects.active)

    def test_press_filter_ignores_repeat_release_and_dropped_events(self):
        def event(kind, code, value):
            return INPUT_EVENT.pack(1, 0, kind, code, value)

        data = b"".join([
            event(1, 34, 1), event(1, 34, 2), event(1, 34, 0),
            event(0, 3, 0), event(1, 103, 1), event(0, 0, 0), event(1, 103, 1),
        ])
        with patch("wonder_effects.key_input_node"), patch("wonder_effects.os.open"):
            reader = KeyInput(Path("/dev/hidraw0"))
        with patch("wonder_effects.os.read", return_value=data):
            self.assertEqual(list(reader.presses()), [KEY_POSITIONS["g"], KEY_POSITIONS["up"]])


if __name__ == "__main__":
    unittest.main()
