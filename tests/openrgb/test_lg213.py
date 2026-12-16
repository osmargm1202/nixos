import importlib.util
import json
import sys
import tempfile
import types
import unittest
from dataclasses import dataclass
from pathlib import Path
from unittest.mock import MagicMock, call, patch


@dataclass(frozen=True)
class RGBColor:
    red: int
    green: int
    blue: int


fake_openrgb = types.ModuleType("openrgb")
fake_openrgb.OpenRGBClient = MagicMock
fake_utils = types.ModuleType("openrgb.utils")
fake_utils.RGBColor = RGBColor
sys.modules["openrgb"] = fake_openrgb
sys.modules["openrgb.utils"] = fake_utils

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "nixos/openrgb"))
from g213_lighting import DARK, load_g213_effects, zones_from
from g203_lighting import MouseLighting, mouse_colors, native_wave, select_mouse
from solid_rgb_profile import SolidRGBProfile, dominant_color
from wonder import load_effects, pixels_for

MODULE_PATH = ROOT / "dotfiles/config/users/osmarg/programs/openrgb/.config/openrgb/lg213/main.py"
SPEC = importlib.util.spec_from_file_location("lg213_main", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
lg213 = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lg213)


class ApplicationConfigurationTests(unittest.TestCase):
    def write_config(self, payload):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / "apps.json"
        path.write_text(json.dumps(payload), encoding="utf-8")
        return path

    def test_loads_color_and_matches_application_class(self):
        path = self.write_config({"applications": [{
            "name": "Sample",
            "windowClasses": ["sample"],
            "notificationNames": ["Sample"],
            "color": "#F28C28",
        }]})
        rules = lg213.load_application_rules(path)
        self.assertEqual(rules[0].color, RGBColor(242, 140, 40))
        match = lg213.match_rule(rules, "sample", "window_classes")
        self.assertEqual(match.name, "Sample")
        self.assertIs(
            lg213.match_rule(rules, "SAMPLE", "notification_names"), rules[0]
        )

    def test_missing_or_invalid_root_config_returns_no_rules(self):
        self.assertEqual(lg213.load_application_rules(Path("/missing/apps.json")), [])
        path = self.write_config({"applications": "invalid"})
        self.assertEqual(lg213.load_application_rules(path), [])

    def test_malformed_json_returns_no_rules(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / "apps.json"
        path.write_text('{"applications": [', encoding="utf-8")

        self.assertEqual(lg213.load_application_rules(path), [])

    def test_invalid_entry_is_skipped_without_losing_valid_entry(self):
        path = self.write_config({"applications": [
            {"name": "Bad", "windowClasses": ["bad"], "color": "orange"},
            {"name": "Steam", "windowClasses": ["steam"], "color": "#0000FF"},
        ]})
        rules = lg213.load_application_rules(path)
        self.assertEqual([rule.name for rule in rules], ["Steam"])


class ConfiguredRuntimeTests(unittest.TestCase):
    def setUp(self):
        self.red = RGBColor(255, 0, 0)
        self.rule = lg213.ApplicationRule(
            "Discord", ("discord",), ("discord",), self.red
        )
        self.notifier = lg213.G213Notifier([self.rule])
        self.notifier.apply_ambient = MagicMock()

    def test_mapped_focus_sets_uniform_ambient_color(self):
        self.notifier.on_focus("discord")
        self.assertEqual(self.notifier.ambient_color, self.red)
        self.notifier.apply_ambient.assert_called_once_with()

    def test_first_unmapped_focus_restores_base_only_once(self):
        notifier = lg213.G213Notifier([])
        notifier.apply_ambient = MagicMock()

        notifier.on_focus("unmapped-window")
        notifier.on_focus("another-unmapped-window")

        self.assertIsNone(notifier.ambient_color)
        notifier.apply_ambient.assert_called_once_with()

    @patch.object(lg213.threading, "Thread")
    def test_mapped_notification_starts_blink(self, thread):
        self.notifier.on_notification("Discord")
        thread.assert_called_once_with(
            target=self.notifier.blink, args=(self.red,), daemon=True
        )
        thread.return_value.start.assert_called_once_with()

    def test_repository_configuration_has_expected_names_and_colors(self):
        rules = lg213.load_application_rules(
            ROOT / "dotfiles/config/users/osmarg/programs/openrgb/.config/openrgb/lg213/apps.json"
        )
        self.assertEqual(
            {rule.name: rule.color for rule in rules},
            {
                "Discord": RGBColor(255, 0, 0),
                "Dota": RGBColor(255, 0, 0),
                "Steam": RGBColor(0, 0, 255),
            },
        )


class FakeDevice:
    name = "Logitech G213"

    def __init__(self, led_count=5):
        self.leds = [object() for _ in range(led_count)]


class KeyboardConnectionTests(unittest.TestCase):
    @patch.object(lg213, "request_rescan")
    @patch.object(lg213, "OpenRGBClient")
    def test_waits_for_usb_then_rescans_and_connects(self, client, rescan):
        notifier = lg213.G213Notifier([])
        notifier.sync_keyboard(())
        client.assert_not_called()
        rescan.assert_not_called()

        client.return_value.devices = []
        ports = (Path("0003:046D:C336.0001"),)
        notifier.sync_keyboard(ports)
        notifier.sync_keyboard(ports)
        rescan.assert_called_once_with()
        self.assertIsNone(notifier.device)

        keyboard = FakeDevice()
        other_driver = FakeDevice(6)
        other_driver.name = "Gaming Keyboard G213"
        client.return_value.devices = [other_driver, keyboard]
        notifier.sync_keyboard(ports)
        self.assertIs(notifier.device, keyboard)

        notifier.sync_keyboard(())
        self.assertIsNone(notifier.device)
        rescan.assert_called_once_with()

        ports = (Path("0003:046D:C336.0002"),)
        notifier.sync_keyboard(ports)
        self.assertEqual(rescan.call_count, 2)
        self.assertIsNone(notifier.device)
        notifier.sync_keyboard(ports)
        self.assertIs(notifier.device, keyboard)


class G213NotifierTests(unittest.TestCase):
    def setUp(self):
        self.notifier = lg213.G213Notifier()
        self.notifier.device = FakeDevice()
        self.notifier.ensure_direct = MagicMock()
        self.notifier._set = MagicMock()
        self.notifier.restore_base = MagicMock()

    @patch.object(lg213.time, "sleep")
    def test_mapped_ambient_color_retries_uniform_full_device_frame(self, sleep):
        color = RGBColor(0, 0, 255)
        self.notifier.ambient_color = color

        self.notifier.apply_ambient()

        frame = [color] * 5
        self.notifier.ensure_direct.assert_called_once_with()
        self.assertEqual(
            self.notifier._set.call_args_list,
            [call(frame), call(frame), call(frame), call(frame)],
        )
        self.assertEqual(
            sleep.call_args_list,
            [call(0.12), call(0.12), call(0.12)],
        )
        self.notifier.restore_base.assert_not_called()

    @patch.object(lg213.time, "sleep")
    def test_unmapped_focus_restores_profile_without_retries(self, sleep):
        self.notifier.ambient_color = None

        self.notifier.apply_ambient()

        self.notifier.restore_base.assert_called_once_with()
        self.notifier.ensure_direct.assert_not_called()
        self.notifier._set.assert_not_called()
        sleep.assert_not_called()

    @patch.object(lg213.time, "sleep")
    def test_notification_blink_frames_and_cadence_remain_unchanged(self, sleep):
        self.notifier.apply_ambient = MagicMock()
        base = RGBColor(255, 0, 0)
        white = RGBColor(255, 255, 255)
        dim = RGBColor(63, 0, 0)
        off = RGBColor(0, 0, 0)
        on = [base, white, dim, base, white]

        self.notifier.blink(base)

        self.notifier.ensure_direct.assert_called_once_with()
        self.assertEqual(
            self.notifier._set.call_args_list,
            [call(on), call([off] * 5)] * 3,
        )
        self.assertEqual(sleep.call_args_list, [call(0.5)] * 6)
        self.notifier.apply_ambient.assert_called_once_with()


class G213LightingTests(unittest.TestCase):
    def test_profile_uses_one_color_across_five_zones_and_inverts(self):
        effects = load_g213_effects(ROOT / "nixos/openrgb/wonder-effects.json")
        base = pixels_for("#123456", 0)
        self.assertEqual(zones_from(base), (RGBColor(18, 52, 86),) * 5)
        effects.preview("inverted fade", 0)
        self.assertEqual(zones_from(effects.render(base, DARK, 2)), (RGBColor(237, 203, 169),) * 5)
        self.assertEqual(effects.render(base, DARK, 4), base)

    def test_g213_uses_only_the_full_rainbow_and_inversion(self):
        effects = load_g213_effects(ROOT / "nixos/openrgb/wonder-effects.json")
        self.assertFalse(effects.on_key_press)
        self.assertFalse(effects.preview("short rainbow", 0))
        effects.reset(0)
        for timestamp, expected in ((15, "invertFade"), (22.5, "rainbowSweep"),
                                    (45, "invertFade"), (52.5, "rainbowSweep")):
            effects.render(DARK, DARK, timestamp)
            self.assertEqual(effects.active[0].name, expected)
        self.assertIs(effects.render(DARK, DARK, 60), DARK)

    def test_wallpaper_favors_a_bright_common_color_over_darkness_and_tiny_highlights(self):
        pixels = bytes((0, 0, 0)) * 35 + bytes((12, 20, 30)) * 30
        pixels += bytes((30, 145, 220)) * 10 + bytes((255, 255, 255)) * 2
        self.assertEqual(dominant_color(pixels), "#1d8bd3")
        self.assertEqual(dominant_color(bytes(30)), "#000000")

    def test_app_uses_static_g213_override_or_shared_color(self):
        profile = SolidRGBProfile(ROOT / "nixos/openrgb/wonder-profiles.json", "G213")
        for identity, color in (("firefox", "#FF7139"), ("discord", "#5865F2"), ("dota2", "#FF2020")):
            with patch("solid_rgb_profile.focused_app", return_value=[identity]):
                self.assertEqual(profile.refresh(0), color)


class G203LightingTests(unittest.TestCase):
    def test_selects_just_one_g203_controller_and_prefers_direct_rgb(self):
        def device(name, modes, led_count=3):
            return types.SimpleNamespace(name=name, leds=[None] * led_count,
                                         modes=[types.SimpleNamespace(name=mode) for mode in modes])

        other = device("Logitech G213", ("Direct",), 5)
        generic = device("G203 LIGHTSYNC Gaming Mouse", ("Direct", "Static"))
        mapped = device("Logitech G203 Lightsync", ("Direct", "Static"))
        self.assertEqual(select_mouse([mapped, other, generic]), (generic, "Direct"))
        self.assertEqual(select_mouse([other]), (None, None))
        static = device("Logitech G203 Lightsync", ("Static",), 1)
        self.assertEqual(select_mouse([other, static]), (static, "Static"))

    def test_mouse_uses_four_waves_and_one_inversion_per_minute(self):
        effects = load_effects(ROOT / "nixos/openrgb/g203-effects.json")
        base = pixels_for("#123456", 0)
        effects.reset(0)
        for now, name, width in ((7.5, "rainbowSweep", 0.42), (15, "invertFade", 0.42),
                                 (22.5, "rainbowSweep", 1), (37.5, "rainbowSweep", 0.42),
                                 (52.5, "rainbowSweep", 1)):
            self.assertIs(effects.render(base, DARK, now - 0.01), base)
            effects.render(base, DARK, now)
            self.assertEqual((effects.active[0].name, effects.active[0].width), (name, width))

    def test_software_wave_fallback_restores_three_uniform_colors(self):
        effects = load_effects(ROOT / "nixos/openrgb/g203-effects.json")
        base = pixels_for("#123456", 0)
        self.assertTrue(effects.preview("full rainbow", 0))
        middle = mouse_colors(effects.render(base, DARK, 3))
        self.assertEqual(len(set(middle)), 3)
        self.assertEqual(mouse_colors(effects.render(base, DARK, 6)), (RGBColor(18, 52, 86),) * 3)

    def test_native_wave_is_selected_once_and_returns_to_direct(self):
        lighting = MouseLighting(ROOT / "nixos/openrgb")
        self.addCleanup(lighting.worker.shutdown)
        lighting.device = MagicMock()
        lighting.sync = MagicMock()
        lighting.mode = "Direct"
        lighting.color = "#123456"
        lighting.next_focus = 100
        lighting.device.modes = [
            types.SimpleNamespace(name="Wave", speed=0, speed_min=20000, speed_max=1000),
            types.SimpleNamespace(name="Color Wave", speed=80, speed_min=1, speed_max=100),
        ]
        lighting.wave_mode = native_wave(lighting.device)
        lighting.effects.reset(0)
        self.assertEqual(lighting.wave_mode, "Color Wave")
        lighting.tick(1, "short rainbow", wall_now=1)
        lighting.tick(2, None, wall_now=2)
        lighting.device.set_mode.assert_called_once_with("Color Wave", save=False)
        lighting.device.set_colors.assert_not_called()
        lighting.tick(5, None, wall_now=5)
        self.assertEqual(lighting.device.set_mode.call_args_list, [
            call("Color Wave", save=False), call("Direct", save=False),
        ])
        lighting.device.set_colors.assert_called_once_with([RGBColor(18, 52, 86)] * 3, fast=True)

    def test_keyboard_and_mouse_align_even_with_different_start_times(self):
        keyboard = load_effects(ROOT / "nixos/openrgb/wonder-effects.json")
        mouse = load_effects(ROOT / "nixos/openrgb/g203-effects.json")
        reference = 1_800_000_000
        keyboard.reset(100, wall_now=reference + 2)
        mouse.reset(23, wall_now=reference + 12)
        for timestamp, seconds, effect, duration in ((15.08, 15, "invertFade", 4),
                                                     (22.62, 22.5, "rainbowSweep", 6)):
            for device, now in ((keyboard, 98 + timestamp), (mouse, 11 + timestamp)):
                device.render(DARK, DARK, now, wall_now=reference + timestamp)
                active, started = device.active
                self.assertEqual(active.name, effect)
                self.assertEqual(active.duration, duration)
                self.assertAlmostEqual(now - started, timestamp - seconds, places=5)


if __name__ == "__main__":
    unittest.main()
