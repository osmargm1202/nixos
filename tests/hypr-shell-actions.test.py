#!/usr/bin/env python3
"""Exercise the shared Hyprland shell router without opening desktop panels."""

import os
from pathlib import Path
import subprocess
import tempfile


root = Path(__file__).resolve().parents[1]
router = root / "dotfiles/config/profiles/hyprland/.local/bin/orgm-shell-preview"
with tempfile.TemporaryDirectory(prefix="hypr-shell-actions-") as directory:
    workspace = Path(directory)
    runtime = workspace / "runtime"
    runtime.mkdir()
    binaries = workspace / "bin"
    binaries.mkdir()
    test_router = binaries / router.name
    test_router.write_bytes(router.read_bytes())
    data = workspace / "data"
    state = workspace / "state"
    minflair = workspace / "minflair"
    assets = data / "orgm-shell-trials/packages"

    def executable(path, code='printf "%s\\n" "${0##*/}" "$@"'):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("#!/bin/sh\n" + code + "\n")
        path.chmod(0o755)

    for name in ("noctalia", "orgm-caelestia-shell", "orgm-hyde", "qs", "rofi", "fallback"):
        executable(binaries / name)
    executable(binaries / "systemctl", "printf '5678\\n'")
    executable(minflair / "bin/awww-daemon")
    executable(minflair / "quickshell/shell.qml", "")
    executable(minflair / "quickshell/Modules/ScreenCapture/scripts/screenshot.sh")
    executable(assets / "ml4w/bin/awww-daemon")
    executable(assets / "hyde/bin/awww")
    executable(state / "orgm-shell-trials/ml4w/.config/ml4w/scripts/ml4w-screenshot")
    (assets / "ml4w/rofi").mkdir()
    (assets / "ml4w/rofi/config.rasi").write_text("")
    environment = dict(os.environ, XDG_RUNTIME_DIR=str(runtime), XDG_DATA_HOME=str(data),
                       XDG_STATE_HOME=str(state), ORGM_MINFLAIR_ASSETS=str(minflair),
                       PATH=f"{binaries}:{os.environ['PATH']}")

    def action(profile, name, *expected):
        (runtime / "orgm-shell-preview.mode").write_text(profile + "\n")
        actual = subprocess.check_output(
            ["bash", test_router, "action", name, "fallback"], env=environment, text=True
        ).splitlines()
        assert actual == list(expected), (profile, name, actual)

    action("base", "launcher", "fallback")
    action("base", "screenshot", "fallback")
    action("noctalia", "launcher", "noctalia", "msg", "panel-toggle", "launcher")
    action("noctalia", "screenshot", "noctalia", "msg", "screenshot-region")
    action("noctalia", "screenshot-full", "noctalia", "msg", "screenshot-fullscreen")
    action("caelestia", "launcher", "orgm-caelestia-shell", "ipc", "call", "drawers", "toggle", "launcher")
    action("caelestia", "screenshot", "orgm-caelestia-shell", "ipc", "call", "picker", "open")
    action("ml4w", "launcher", "rofi", "-show", "drun", "-replace", "-i", "-config", str(runtime / "orgm-ml4w-config.rasi"))
    action("ml4w", "screenshot", "ml4w-screenshot")
    action("hyde", "launcher", "orgm-hyde", "launcher")
    action("hyde", "screenshot", "orgm-hyde", "screenshot")
    for name, widget in (("launcher", "launcher"), ("control", "controlCenter"),
                         ("screenshot", "screenshot"), ("clipboard", "clipboard"), ("power", "powerMenu")):
        action("minflair", name, "qs", "ipc", "--pid", "5678", "call", "widgets", "toggle", widget)
    action("minflair", "screenshot-full", "screenshot.sh", "full")
    action("minflair", "switcher", "fallback")

print("PASS: desktop launcher and screenshot dispatch for all six profiles")
