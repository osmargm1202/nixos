#!/bin/bash
# Supervisor of the design desktop (PID 1 of the container): virtual display with VNC, noVNC for
# the browser, i3, and Blender + CADCraft + SolidCraft kept open (restarted if closed or crashed).
# CADCraft and SolidCraft start from .../current on every launch, so a restart picks up an update.
set -u
export HOME="${HOME:-/home/osmarg}"
export DISPLAY=:90
export LIBGL_ALWAYS_SOFTWARE=1
export __GLX_VENDOR_LIBRARY_NAME=mesa
bind="${VNC_BIND:-127.0.0.1}"
geometry="${GEOMETRY:-1920x1080}"
cad="${CADCRAFT_DIR:?CADCRAFT_DIR}/bin/cadcraft"
solid="${SOLIDCRAFT_DIR:-}/bin/solidcraft"

mkdir -p "$HOME/.vnc" "$HOME/.config/i3" "$HOME/.config/blender"
cp /opt/design/i3.conf "$HOME/.config/i3/config"
if [[ -f /run/design/vnc-password ]]; then
  tr -d '\n' </run/design/vnc-password | vncpasswd -f >"$HOME/.vnc/passwd"
  chmod 600 "$HOME/.vnc/passwd"
else
  echo "no VNC password file: refusing to start an open display" >&2
  exit 1
fi

# The MCP addon lives in Blender's user scripts folder (version independent).
bver="$(blender --version 2>/dev/null | sed -n 's/^Blender \([0-9]*\.[0-9]*\).*/\1/p' | head -1)"
addons="$HOME/.config/blender/${bver:-5.0}/scripts/addons"
mkdir -p "$addons"
cp /opt/design/blender_mcp.py "$addons/blender_mcp.py"

rm -f /tmp/.X11-unix/X90 /tmp/.X90-lock
Xvnc "$DISPLAY" -geometry "$geometry" -depth 24 -nolisten tcp \
  -rfbport 5990 -interface "$bind" -SecurityTypes VncAuth -rfbauth "$HOME/.vnc/passwd" \
  -AlwaysShared -ac &
for _ in $(seq 1 50); do [[ -S /tmp/.X11-unix/X90 ]] && break; sleep 0.2; done
/opt/venv/bin/websockify --web /opt/novnc "$bind:6080" "$bind:5990" &
xsetroot -solid '#1d2021'
i3 -c "$HOME/.config/i3/config" &
sleep 2

# Keep a program running: restart it a few seconds after it exits.
keep() {
  local name="$1"; shift
  while true; do
    "$@" >>"$HOME/$name.log" 2>&1
    echo "$(date -Is) $name exited, restarting" >>"$HOME/$name.log"
    sleep 5
  done
}
i3-msg workspace 1 >/dev/null
keep blender blender --python /opt/design/blender-start.py &
sleep 10
i3-msg workspace 2 >/dev/null
keep cadcraft "$cad" --control 7979 &
sleep 6
if [[ -n "${SOLIDCRAFT_DIR:-}" ]]; then
  i3-msg workspace 3 >/dev/null
  keep solidcraft "$solid" --control 7878 &
  sleep 6
fi
i3-msg workspace 1 >/dev/null

# The container ends (and is restarted by systemd) when the display server dies.
wait -n
echo "a supervised process ended; stopping" >&2
exit 1
