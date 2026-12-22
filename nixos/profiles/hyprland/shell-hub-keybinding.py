"""Seed the stock Hyprland config or update just its shell selector shortcut."""

from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile


config, defaults = map(Path, sys.argv[1:])
binding = '  hl.bind(mainMod .. " + ALT + P", hl.dsp.exec_cmd("orgm-shell-hub"))'
legacy = re.compile(
    r'^  hl\.bind\(mainMod \.\. " \+ ALT \+ (?:F12|P)", '
    r'hl\.dsp\.exec_cmd\("orgm-shell-preview"\)\)$',
    re.MULTILINE,
)

if not config.exists():
    shutil.copytree(defaults, config)
    for path in [config, *config.rglob("*")]:
        if not path.is_symlink():
            path.chmod(path.stat().st_mode | stat.S_IWUSR)

keybindings = config / "lua/keybindings.lua"
if not keybindings.is_file():
    sys.exit("Shell Hub: no se encontró lua/keybindings.lua en " + str(config))

original = keybindings.read_text()
if binding in original or 'hl.bind(mainMod .. " + ALT + P", hl.dsp.exec_cmd(shell_hub))' in original:
    sys.exit(0)
if re.search(r'" \+ ALT \+ [Pp]"', original) and not legacy.search(original):
    sys.exit("Shell Hub: Win+Alt+P ya tiene otra función en " + str(keybindings))

updated, replaced = legacy.subn(binding, original, count=1)
if not replaced:
    anchor = "  -- Help / launchers.\n"
    if anchor not in original:
        sys.exit("Shell Hub: no se encontró la sección de atajos en " + str(keybindings))
    updated = original.replace(anchor, anchor + binding + "\n", 1)

with tempfile.NamedTemporaryFile("w", dir=keybindings.parent, delete=False) as output:
    output.write(updated)
    temporary = Path(output.name)
temporary.chmod(stat.S_IMODE(keybindings.stat().st_mode) | stat.S_IWUSR)
temporary.replace(keybindings)
