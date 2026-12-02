#!/usr/bin/env python3
"""Menu fallback/dispatch and power confirmation boundaries."""
from pathlib import Path
import runpy
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
MODULE = runpy.run_path(str(ROOT/'dotfiles/config/profiles/sway/.local/bin/orgm-sway'))
ENV = MODULE['main'].__globals__


class Menus(unittest.TestCase):
    def test_cancelled_graphical_menus_never_open_fallback_or_run_actions(self):
        with patch.dict(ENV, graphical_selection=lambda _: (True, ''),
                        menu_context=lambda: {},
                        pick=lambda *a: self.fail('Cancellation must not open Rofi'),
                        run=lambda *a, **kw: self.fail('Cancellation must not run actions')):
            MODULE['power']()

    def test_power_graphical_result_dispatches_only_known_confirmed_actions(self):
        for selection, expected in (('Apagar', [('systemctl', 'poweroff')]),
                                    ('Suspender', [('orgm-qylock', 'lock'), ('systemctl', 'suspend')]),
                                    ('Ahorro', [('orgm-ahorro', 'on')]),
                                    ('arbitrary command', [])):
            calls = []
            with patch.dict(ENV, graphical_selection=lambda _: (True, selection), menu_context=lambda: {},
                            pick=lambda *a: self.fail('QML has already confirmed this selection'),
                            run=lambda *a: calls.append(a)):
                MODULE['power']()
            self.assertEqual(calls, expected)

    def test_rofi_power_fallback_retains_confirmation(self):
        calls = []
        choices = iter(['Apagar', 'Cancelar'])
        with patch.dict(ENV, graphical_selection=lambda _: (False, ''), menu_context=lambda: {},
                        pick=lambda *a: next(choices), run=lambda *a: calls.append(a)):
            MODULE['power']()
        self.assertFalse(calls)

    def test_rofi_launcher_reads_validated_active_palette(self):
        with patch.dict(ENV, menu_colors=lambda: dict(bg='#123456', surface='#234567', fg='#ffffff',
                        muted='#888888', accent='#abcdef', error='#ff0000')):
            result = MODULE['launcher_theme']()
        self.assertIn('bg-panel: #123456eb;', result)
        self.assertIn('accent: #abcdef;', result)


if __name__ == '__main__':
    unittest.main()
