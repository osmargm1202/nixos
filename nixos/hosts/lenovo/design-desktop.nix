# Design desktop (Lenovo): Arch + i3 in a rootless Podman container on a virtual display, with
# Blender (MCP addon on 127.0.0.1:9876), CADCraft (control port 127.0.0.1:7979) and SolidCraft
# (control port 127.0.0.1:7878) always open. CADCraft and SolidCraft run from
# ~/.local/opt/<app>/current, kept at the latest release by ~/Code/orgm-craft (craft-update + timer).
# Remote desktop over the tailnet only: VNC :5990 and noVNC http://<tailscale ip>:6080 (password in
# ~/.config/design-desktop/vnc-password, generated on first start, never in the repo).
# The agents on the host reach both programs through the host network (see design-desktop/README.md).
{ config, pkgs, lib, userName, ... }:
let
  home = config.users.users.${userName}.home;
  src = ./design-desktop;
  # The image is rebuilt only when the recipe changes.
  tag = "localhost/design-desktop:${builtins.substring 0 12 (builtins.hashString "sha256"
    (lib.concatMapStrings (f: builtins.readFile (src + "/${f}")) [ "Containerfile" "entrypoint.sh" "i3.conf" "blender-start.py" "blender_mcp.py" ]))}";
  opt = "${home}/.local/opt";
  state = "${home}/.local/share/design-desktop";
  podman = "${config.virtualisation.podman.package}/bin/podman";
  tailscale = "${config.services.tailscale.package}/bin/tailscale";
  start = pkgs.writeShellScript "design-desktop-start" ''
    set -euo pipefail
    mkdir -p ${opt}/cadcraft ${opt}/solidcraft ${state}/home "${home}/.config/design-desktop" "${home}/Nextcloud" "${home}/Code"
    pw="${home}/.config/design-desktop/vnc-password"
    if [ ! -s "$pw" ]; then
      umask 077
      ${pkgs.openssl}/bin/openssl rand -base64 9 | tr -d '/+=\n' | cut -c1-8 > "$pw"
    fi
    if ! ${podman} image exists ${tag}; then
      ${podman} build -t ${tag} ${src}
    fi
    ip=""
    for _ in $(seq 1 60); do
      ip="$(${tailscale} ip -4 2>/dev/null | head -1 || true)"
      [ -n "$ip" ] && break
      sleep 2
    done
    [ -n "$ip" ] || { echo "no tailscale address: not exposing the display"; exit 1; }
    exec ${podman} run --rm --replace --name design-desktop \
      --userns=keep-id --network=host --shm-size=2g \
      --device /dev/dri \
      -e HOME=/home/${userName}/.local/share/design-desktop/home \
      -e VNC_BIND="$ip" -e CADCRAFT_DIR=${opt}/cadcraft/current -e SOLIDCRAFT_DIR=${opt}/solidcraft/current -e GEOMETRY=1920x1080 \
      -v ${state}/home:/home/${userName}/.local/share/design-desktop/home \
      -v ${home}/Nextcloud:${home}/Nextcloud \
      -v ${home}/Code:${home}/Code \
      -v ${opt}/cadcraft:${opt}/cadcraft:ro \
      -v ${opt}/solidcraft:${opt}/solidcraft:ro \
      -v "$pw":/run/design/vnc-password:ro \
      ${tag}
  '';
in {
  systemd.user.services.design-desktop = {
    description = "Design desktop: Blender + CADCraft + SolidCraft on a virtual i3 display";
    wantedBy = [ "default.target" ];
    after = [ "network-online.target" ];
    path = [ pkgs.coreutils pkgs.gnugrep ];
    environment.PATH = lib.mkForce "/run/wrappers/bin:${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.shadow ]}";
    serviceConfig = {
      ExecStart = start;
      Restart = "always";
      RestartSec = 15;
      TimeoutStartSec = "60min"; # first start builds the image
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 5990 6080 ];

  # https://cad.or-gm.com: the browser view (noVNC) over HTTPS, tailnet only like the hub. The
  # hub adds the name to its certificate and points its DNS at this host's Tailscale IP; nginx
  # answers only Tailscale addresses. noVNC listens on the Tailscale IP (VNC_BIND), not loopback.
  services.orgm-agents.extraDomains = [ "cad.or-gm.com" ];
  services.nginx.virtualHosts."cad.or-gm.com" = {
    forceSSL = true;
    useACMEHost = config.services.orgm-agents.domain;
    extraConfig = config.services.orgm-agents.tailnetAllow;
    locations."= /".return = "302 /vnc.html?autoconnect=1&resize=remote&reconnect=1";
    locations."/" = {
      proxyPass = "http://100.112.28.88:6080";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_buffering off;
        proxy_read_timeout 1d;
        proxy_send_timeout 1d;
      '';
    };
  };
}
