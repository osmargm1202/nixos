import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "nixos/openrgb"))

from wonder import pixels_for
from wonder_effects import Effects, TimedEffect
from wonder_shortcuts import KEY_OFFSETS, MODIFIER_BLUE, SHORTCUT_RED, shortcut_colors


class ShortcutTests(unittest.TestCase):
    def test_gnome_includes_current_custom_bindings_and_enabled_clipboard(self):
        media = """[/]
custom-keybindings=['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/editor/']
screensaver=['<Super>l']
[custom-keybindings/editor]
binding='<Alt><Super>e'
command='editor'
[custom-keybindings/unused]
binding='<Super>w'
command='browser'
"""

        def command(*args):
            if args[:2] == ("gsettings", "list-recursively") and args[2] == "org.gnome.desktop.wm.keybindings":
                return "org.gnome.desktop.wm.keybindings close ['<Super>q', '<Alt>F4']"
            if args[:2] == ("dconf", "dump"):
                return media
            if args[0] == "gnome-extensions":
                return "clipboard-indicator@tudmotu.com\n"
            if args[-1].endswith("toggle-menu"):
                return "['<Super>v']"
            return ""

        with patch("wonder_shortcuts.command", side_effect=command):
            colors = shortcut_colors("gnome")
        self.assertEqual({key for key, offset in KEY_OFFSETS.items() if colors.get(offset) == SHORTCUT_RED},
                         {"q", "l", "e", "v"})
        self.assertEqual(colors[KEY_OFFSETS["left_win"]], MODIFIER_BLUE)

    def test_hyprland_highlights_super_bindings_in_the_global_map_only(self):
        binds = [
            {"modmask": 64, "key": "W"},
            {"modmask": 65, "key": "p"},
            {"modmask": 64, "key": "", "keycode": 28},
            {"modmask": 8, "key": "e"},
            {"modmask": 64, "key": "q", "submap": "resize"},
        ]
        with patch("wonder_shortcuts.command", return_value=json.dumps(binds)):
            colors = shortcut_colors("hyprland")
        self.assertEqual({key for key, offset in KEY_OFFSETS.items() if colors.get(offset) == SHORTCUT_RED},
                         {"w", "p", "t"})
        self.assertEqual(colors[KEY_OFFSETS["left_shift"]], MODIFIER_BLUE)
        self.assertEqual(shortcut_colors("sway"), {})

    def test_shortcut_fade_is_separate_from_inversion_and_grays_out_other_keys(self):
        base = pixels_for("#224466", 0)
        dark = pixels_for("#000000", 0)
        effects = Effects(periodic=[
            TimedEffect("invertFade", 30, 2, start_after=15),
            TimedEffect("shortcutFade", 30, 2),
        ])
        effects.reset(0)
        effect_colors = {KEY_OFFSETS["left_win"]: MODIFIER_BLUE, KEY_OFFSETS["q"]: SHORTCUT_RED}
        self.assertEqual(effects.render(base, dark, 15, shortcut_key_colors=effect_colors), base)
        inverted = effects.render(base, dark, 16, shortcut_key_colors=effect_colors)
        win = KEY_OFFSETS["left_win"]
        self.assertEqual(inverted[win:win + 3], bytes((221, 187, 153)))
        self.assertIs(effects.render(base, dark, 17, shortcut_key_colors=effect_colors), base)
        self.assertEqual(effects.render(base, dark, 30, shortcut_key_colors=effect_colors), base)
        frame = effects.render(base, dark, 31, shortcut_key_colors=effect_colors)
        for name, color in (("left_win", MODIFIER_BLUE), ("q", SHORTCUT_RED), ("z", (64, 64, 64))):
            offset = KEY_OFFSETS[name]
            self.assertEqual(frame[offset:offset + 3], bytes(color))
        self.assertIs(effects.render(base, dark, 32, shortcut_key_colors=effect_colors), base)


if __name__ == "__main__":
    unittest.main()
