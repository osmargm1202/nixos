#!/usr/bin/env python3
"""A fresh osmar (no nwg-displays file) must start DP-3 in SDR: auto HDR loops on NVIDIA."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1] / "dotfiles/config/hosts"
TAIL = "profiles/hyprland/.config/hypr/lua/monitors"
STUB = """
hl = setmetatable({
  config = function(t) for k, v in pairs(t) do print("config " .. k .. "=" .. tostring(v)) end end,
  monitor = function(t) for k, v in pairs(t) do print(t.output .. " " .. k .. "=" .. tostring(v)) end end,
}, { __index = function() return function() end end })
dofile(os.getenv("HOME") .. "/.config/hypr/lua/monitors/osmar.lua")
"""


class OsmarMonitors(unittest.TestCase):
    def test_fresh_install_layout_is_sdr(self):
        lua = shutil.which("lua") or shutil.which("luajit")
        if not lua:
            self.skipTest("lua not available")
        with tempfile.TemporaryDirectory() as home:
            target = pathlib.Path(home, ".config/hypr/lua/monitors")
            target.mkdir(parents=True)
            shutil.copy(ROOT / "orgm" / TAIL / "orgm.lua", target)
            shutil.copy(ROOT / "osmar" / TAIL / "osmar.lua", target)
            out = subprocess.run([lua, "-"], input=STUB, text=True, check=True,
                                 capture_output=True, env={"HOME": home}).stdout.splitlines()
        for line in ("config render.cm_auto_hdr=0", "DP-3 cm=srgb", "DP-3 bitdepth=8",
                     "DP-3 supports_hdr=-1", "DP-3 mode=2560x1440@164.96", "DP-3 scale=1"):
            self.assertIn(line, out)


if __name__ == "__main__":
    unittest.main()
