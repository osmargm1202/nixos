import json
from pathlib import Path
import sys
import unittest


ROOT = Path(__file__).resolve().parents[2] / "nixos/openrgb"
sys.path.insert(0, str(ROOT))

from wonder import KEY_LEDS, key_profile_pixels


def rgb(frame, key):
    offset = KEY_LEDS[key] * 4 + 1
    return tuple(frame[offset:offset + 3])


class KeyProfileTests(unittest.TestCase):
    def test_modifiers_use_their_own_color_and_default_to_the_key_color(self):
        rule = {"name": "Test", "color": "#FF8000", "keyProfile": {
            "background": "#202020", "keyColor": "#FF0000", "modifierColor": "#0064FF",
            "modifiers": ["left_ctrl"], "keys": ["w"]}}
        frame = key_profile_pixels(rule)
        self.assertEqual(rgb(frame, "left_ctrl"), (0, 100, 255))
        self.assertEqual(rgb(frame, "w"), (255, 0, 0))
        self.assertEqual(rgb(frame, "space"), (32, 32, 32))
        del rule["keyProfile"]["keyColor"], rule["keyProfile"]["modifierColor"]
        frame = key_profile_pixels(rule)
        self.assertEqual(rgb(frame, "left_ctrl"), (255, 128, 0))

    def test_kitty_marks_ctrl_shift_blue_and_its_shortcut_keys_red(self):
        config = json.loads((ROOT / "wonder-profiles.json").read_text())
        kitty = next(rule for rule in config["applications"] if rule["name"] == "Kitty")
        self.assertEqual(kitty["mode"], "keys")
        frame = key_profile_pixels(kitty)
        for modifier in ("left_ctrl", "right_ctrl", "left_shift", "right_shift"):
            self.assertEqual(rgb(frame, modifier), (0, 100, 255))
        for key in ("w", "t", "q", "n", "enter", "right", "left", "c", "v"):
            self.assertEqual(rgb(frame, key), (255, 0, 0))
        self.assertEqual(rgb(frame, "space"), (32, 32, 32))
        self.assertEqual(rgb(frame, "i"), (32, 32, 32))


if __name__ == "__main__":
    unittest.main()
