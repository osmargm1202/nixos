#!/usr/bin/env python3
"""Invoker practice macros: sane spell table, dota2-only scope, wired into gaming."""
import re,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SRC=(ROOT/'nixos/gaming/invoker-macros.nix').read_text()
SPELLS=re.findall(r'key = "(KEY_KP\d)"; orbs = "([QWE]{3})"; name = "([^"]+)"',SRC)
class Invoker(unittest.TestCase):
    def test_all_ten_invoker_spells_have_unique_keys_and_orbs(self):
        self.assertEqual(len(SPELLS),10)
        self.assertEqual(len({k for k,_,_ in SPELLS}),10)
        # Each spell is a distinct orb combination (order-insensitive, as in the game).
        self.assertEqual(len({''.join(sorted(o)) for _,o,_ in SPELLS}),10)
    def test_known_recipes(self):
        recipes={n:''.join(sorted(o)) for _,o,n in SPELLS}
        self.assertEqual(recipes['Sun Strike'],'EEE')
        self.assertEqual(recipes['Cold Snap'],'QQQ')
        self.assertEqual(recipes['Deafening Blast'],'EQW')
        self.assertEqual(recipes['Tornado'],'QWW')
    def test_only_active_in_dota(self):
        self.assertIn('application.only = [ "dota2" ]',SRC)
    def test_wired_into_gaming(self):
        d=(ROOT/'nixos/gaming/default.nix').read_text()
        self.assertIn('./invoker-macros.nix',d)
        self.assertIn('orgm.gaming.invoker.enable = true',d)
if __name__=='__main__':
    unittest.main()
