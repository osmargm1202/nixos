# Wallpaper carousel provenance

Adapted from shadowofdominance/swaydots:
https://github.com/shadowofdominance/swaydots

Upstream revision: `4e61255e006de0f994ae21cfeab9bac5ccd58acc`.
Source paths: `.config/quickshell/menus/modules/{WallpaperPicker,PowerMenu}.qml`,
`components/{MenuWindow,Surface}.qml`, `config/Style.qml`.

The upstream README grants permission as follows:

> Feel free to use, modify, and share. A star is appreciated. ⭐

No separate license file was present in that revision; no different license
is claimed here. Keep this attribution when redistributing these adaptations.

Local adaptations: dedicated on-demand shell, profile palette/catalog,
argument-vector Sway backend, current-monitor selection, Spanish labels,
apply-error handling and process exit after closing. `menus.qml` also hosts
the adapted power menu and a local profile selector with saved-wallpaper
previews, reusing the same components. Power actions are performed by the
existing local backend after closing; logout/reboot/poweroff require an
explicit confirmation. Network menus and upstream wallpaper scripts are excluded.

The locally authored ControlMenu, AudioMenu, AudioOsd, ClipboardMenu and WindowSwitcher
reuse these primitives. They use the existing Sway/session backends, native
Quickshell PipeWire bindings, cliphist and session-only window snapshots.
The local `daemon.qml` entry preloads the seven desktop menus for faster IPC
opening; the original on-demand entrypoints remain available as fallbacks.

Shell carousel preview images are downscaled from the Noctalia project gallery
(Aditya), the Caelestia Shell wallpaper, the Caelestia Desktop HUD repository
preview, and the screenshot in the ML4W project README.

- https://noctalia.dev/shell
- https://github.com/caelestia-dots/shell
- https://github.com/atheon006/caelestia-desktop-hud
- https://github.com/mylinuxforwork/dotfiles
