# Design desktop (Lenovo)

Container `design-desktop` (Arch + i3, TigerVNC virtual display, rootless Podman), started by the
user unit `design-desktop.service` (`../design-desktop.nix`). Blender and CADCraft stay open: if one
is closed or crashes it is restarted five seconds later.

| What | Where |
|---|---|
| Blender 5.x + MCP addon | workspace 1; MCP server on `127.0.0.1:9876` (host network) |
| CADCraft 0.8.0 (`--control 7979`) | workspace 2; control port `127.0.0.1:7979` |
| Remote desktop | VNC `lenovo:5990`, browser `http://lenovo:6080/vnc.html`, tailnet only |
| VNC password | `~/.config/design-desktop/vnc-password` on Lenovo (generated at first start) |
| Container home (settings, logs) | `~/.local/share/design-desktop/home` |
| Shared folders (same paths as the host) | `~/Nextcloud`, `~/Code`, `~/.local/opt/cadcraft` (ro) |

The agents on the host (Claude/Codex sessions in Codeman) use the MCPs registered per user:
`cadcraft` = `cadcraft-cli mcp --connect 127.0.0.1:7979 --lazy` and `blender` = `uvx blender-mcp`.
Paths passed to CADCraft/Blender are the same on both sides, so plans in `~/Nextcloud/Proyectos`
open and save in place. Plotting sheets to PDF/PNG also works without the GUI:
`cadcraft-cli convert plano.dwg plano.pdf`.

CADCraft comes from the vendor tarball (`~/.local/opt/cadcraft/cadcraft-0.8.0-linux-x86_64`, SHA-256
checked against the vendor's `SHA256SUMS.txt`); it is not stored in this repo.

## Rendering
Software GL (llvmpipe) on the virtual display: fine for CAD and the Blender UI; Cycles renders on the
CPU (8 threads). The NVIDIA T500 is still bound to `vfio-pci` (the Windows VM moved to hpebook);
using it in the container needs the NVIDIA driver on the host (boot profile without VFIO) and the
container toolkit, which means a reboot: not done yet.

## Operate
```sh
systemctl --user status design-desktop        # on Lenovo
journalctl --user -u design-desktop -f
podman exec -it design-desktop bash           # inside
tail -f ~/.local/share/design-desktop/home/blender.log   # per-program logs: blender.log, cadcraft.log
```
The first start builds the image (~10 min, 6.5 GB under `~/.local/share/containers`); after a recipe
change the unit builds a new tag by itself.
