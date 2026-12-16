#!/usr/bin/env python3
"""Keep the dota-stats package and the Wi-Fi power-save fix in the shared config."""
import re,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class Protected(unittest.TestCase):
    def test_dota_stats_is_an_input_and_a_user_package(self):
        flake=(ROOT/'flake.nix').read_text()
        self.assertRegex(flake,r'dota-stats\s*=\s*\{\s*url\s*=\s*"git\+https://github\.com/osmargm1202/dota-stats"')
        self.assertIn('"dota-stats"',(ROOT/'flake.lock').read_text())
        common=(ROOT/'nixos/common.nix').read_text()
        self.assertIn('inputs.dota-stats.packages.${pkgs.system}.default',common)
    def test_wifi_power_save_stays_disabled(self):
        # Power save caused sudden ping spikes while gaming on a -71 dBm link (2026-12-16).
        common=(ROOT/'nixos/common.nix').read_text()
        self.assertRegex(common,r'(?m)^\s*networking\.networkmanager\.wifi\.powersave\s*=\s*false;')
if __name__=='__main__':
    unittest.main()
