{ config, lib, pkgs, userName, ... }:
let
  setBootDefault = pkgs.writeShellApplication {
    name = "lenovo-server-boot-default";
    runtimeInputs = [ pkgs.gnused pkgs.systemd ];
    text = ''
      boot_root="''${SYSTEMD_BOOT_ROOT:-/boot}"
      loader_conf="$boot_root/loader/loader.conf"
      entry="$(sed -n 's/^default //p' "$loader_conf")"
      if [[ "$entry" =~ ^nixos-generation-[0-9]+\.conf$ ]] &&
        [[ -f "$boot_root/loader/entries/$entry" ]] &&
        [[ -z "''${SYSTEMD_BOOT_ROOT:-}" && -d /sys/firmware/efi/efivars ]]; then
        bootctl --esp-path="$boot_root" set-default "$entry"
      fi
    '';
  };
in {
  imports = [
    ./windows-vfio.nix
    ./windows-docker.nix
    ./design-desktop.nix
    ../../tmux
    ../../apps/sops.nix
    ../../apps/wifi-profiles.nix
    ../../apps/nextcloud-server.nix
    ../../apps/orgm-agents.nix
    ../../apps/cloudcli.nix
  ];

  # Retain headless services and CLI tools without building a desktop session.
  orgm.user.programs = lib.mkForce [
    "shell" "git" "tmux" "development" "personal-development" "syncthing"
    "containers" "orgm" "ai" "sops" "nextcloud" "tailscale" "neovim" "bitwarden-cli"
  ];
  system.nixos.label = "lenovo-server";

  # This server's own agent hub: administration, billing and quotes (~/Code/amux/PLAN.md §7).
  services.orgm-agents = {
    enable = true;
    dns.manage = true;
    domain = "dis.or-gm.com";
    description = "Diseño: cálculo, planos y modelado";
    # Codeman is retired here (2026-12-30): CloudCLI is the hub's backend. This module still gives
    # the TLS cert, the tailnet-only nginx vhost and the DNS record for dis.or-gm.com; nginx proxies
    # to services.orgm-agents.port, where CloudCLI listens.
    attachOnly = lib.mkForce false;
    settings.CODEMAN_NEW_SESSION_AGENTS = "codex,claude,pi";
  };
  services.cloudcli.enable = true;
  systemd.user.services.codeman.enable = false;
  # System sops must read its age key from the root disk: /home is a separate partition and the
  # systemd initrd activates secrets before it is mounted (502 incident, 2026-12-07).
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";
  # Office Wi-Fi (ORGM5G, ORGM, ARCH) joins by itself; passphrases come from sops (apps/wifi-profiles.nix).
  orgm.wifi.profiles.enable = true;
  # Admin, Vaultwarden, the Cloudflare tunnel `lenovo` and ORGM Automation moved to macbook13
  # on 2026-12-09 (nixos/hosts/macbook13/README.md); Lenovo is the design server now.
  systemd.defaultUnit = "multi-user.target";
  # Keep the existing server mode's network access for its deployed services.
  networking.firewall.allowedTCPPorts = [ 80 443 7236 24800 27015 27036 27037 53317 ];
  networking.firewall.allowedUDPPorts = [ 5353 10400 10401 27015 27036 53317 ];
  environment.etc."orgm/desktop-profile".text = "server\n";
  boot.loader.systemd-boot.configurationLimit = 3;
  boot.loader.systemd-boot.extraInstallCommands = "${setBootDefault}/bin/lenovo-server-boot-default";
}
