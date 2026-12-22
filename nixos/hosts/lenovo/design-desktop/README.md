# Design desktop (Lenovo)

Container `design-desktop` (Arch + i3, TigerVNC virtual display, rootless Podman), started by the
user unit `design-desktop.service` (`../design-desktop.nix`). Blender, CADCraft and SolidCraft stay open: if one
is closed or crashes it is restarted five seconds later.

| What | Where |
|---|---|
| Blender 5.x + MCP addon | workspace 1; MCP server on `127.0.0.1:9876` (host network) |
| CADCraft, latest release (`--control 7979`) | workspace 2; control port `127.0.0.1:7979` |
| SolidCraft, latest release (`--control 7878`) | workspace 3; control port `127.0.0.1:7878` |
| Remote desktop | `https://cad.or-gm.com` (noVNC through nginx, Let's Encrypt cert shared with `dis.or-gm.com`), VNC `lenovo:5990`, or `http://lenovo:6080/vnc.html`; tailnet only (DNS A to the Tailscale IP, nginx allows only Tailscale addresses) |
| VNC password | `~/.config/design-desktop/vnc-password` on Lenovo (generated at first start) |
| Container home (settings, logs) | `~/.local/share/design-desktop/home` |
| Shared folders (same paths as the host) | `~/Nextcloud`, `~/Code`, `~/.local/opt/cadcraft` and `~/.local/opt/solidcraft` (ro) |

The agents on the host (Claude/Codex sessions in Codeman) use the MCPs registered per user:
`cadcraft` = `cadcraft-cli mcp --connect 127.0.0.1:7979 --lazy`, `solidcraft` =
`solidcraft-cli mcp --connect 127.0.0.1:7878` (with `SOLIDCRAFT_CONTROL_DIR` pointing at the token folder in
the container home) and `blender` = `uvx blender-mcp`.
Paths passed to CADCraft/Blender are the same on both sides, so plans in `~/Nextcloud/Proyectos`
open and save in place. Plotting sheets to PDF/PNG also works without the GUI:
`cadcraft-cli convert plano.dwg plano.pdf`.

CADCraft and SolidCraft come from the vendor tarballs (`~/.local/opt/<app>/current`, SHA-256 checked
against the vendor's `SHA256SUMS.txt`); they are not stored in this repo. `~/Code/orgm-craft`
(`craft-update`, user timer `orgm-craft-update.timer`, daily 04:30) moves `current` to each new
release and stops the copy running here; the supervisor relaunches it from the new version. The MCP
servers are the same `*-cli` binaries, so they update with the apps.

## Rendering
Software GL (llvmpipe) on the virtual display: fine for CAD and the Blender UI; Cycles renders on the
CPU (8 threads). The NVIDIA T500 stays bound to `vfio-pci` on purpose: the Windows VM (`lenovo-windows`,
started on demand, no autostart) uses it to automate Windows-only programs, so this container runs without GPU passthrough.

## Operate
```sh
systemctl --user status design-desktop        # on Lenovo
journalctl --user -u design-desktop -f
podman exec -it design-desktop bash           # inside
tail -f ~/.local/share/design-desktop/home/blender.log   # per-program logs: blender.log, cadcraft.log
```
The first start builds the image (~10 min, 6.5 GB under `~/.local/share/containers`); after a recipe
change the unit builds a new tag by itself.
