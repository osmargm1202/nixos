# orgm-server: replaces the Arch Linux host reachable on Tailscale as `orgm`.
# Built by the `terminal` role (same shell/tmux/AI-agent/Syncthing user setup as
# every other host); this file adds only server concerns. See README.md for the
# remote install (nixos-anywhere) and the data cutover.
{ config, lib, pkgs, inputs, userName, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.sops-nix.nixosModules.sops
    ./disk.nix
    ./services.nix
    ./stacks.nix
    ./backup-nextcloud.nix
    ../../tmux
    ../../apps/sops.nix
    ../../apps/cloudflared-token.nix
    ../../apps/orgm-agents.nix
  ];

  options.orgm.server.bootstrap = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      First-boot guard. While true, services that keep state on /home are not
      started automatically, so they cannot initialise empty state over data that
      is still being restored. Set to false after the restore and switch.
    '';
  };

  config = {
    # Same toolbox as the other server (Lenovo): shell, tmux, Syncthing and the
    # Claude Code / Codex / Pi agents. Containers are handled below with Docker.
    orgm.user.programs = lib.mkForce [
      "shell" "git" "tmux" "development" "personal-development" "syncthing"
      "orgm" "ai" "sops" "tailscale" "neovim" "bitwarden-cli"
    ];
    # System sops decrypts during activation, before /home (separate disk) is mounted,
    # so the shared age identity lives on the SSD (installed with nixos-anywhere
    # --extra-files). The user profile keeps its own copy in ~/.config/sops/age.
    sops.age.keyFile = "/var/lib/sops-nix/key.txt";
    sops.secrets.IMMICH_TOKEN = {
      sopsFile = ../../../secrets/shared/orgm-server.yaml;
      owner = userName;
      mode = "0400";
    };

    # Pi-hole owns port 53 on every address: switch the resolved stub (127.0.0.53:53)
    # off and let the host resolve straight against public DNS (independent of Pi-hole).
    services.resolved.settings.Resolve = {
      DNSStubListener = "no";
      DNS = [ "1.1.1.1" "8.8.8.8" ];
    };

    # Existing ext4 data disk (sdb1, never formatted by disko). `nofail` keeps SSH
    # reachable if the disk is missing; services that need it declare RequiresMountsFor.
    fileSystems."/home" = {
      device = "/dev/disk/by-uuid/f163729b-15c2-4199-9749-6bdfe503afc8";
      fsType = "ext4";
      options = [ "nofail" "x-systemd.device-timeout=30s" ];
    };
    zramSwap.enable = true;

    # Cloudflare Tunnel `orgm-server` (remote-managed: ingress rules live in Cloudflare and
    # point at 127.0.0.1 ports; the connector only needs the token).
    sops.secrets."cloudflared-orgm-server-token" = {
      sopsFile = ../../../secrets/shared/cloudflared-orgm-server.yaml;
      key = "token";
    };
    orgm.cloudflared = {
      enable = true;
      tokenFile = config.sops.secrets."cloudflared-orgm-server-token".path;
    };

    # First boot after a nixos-anywhere install (or a restore): set to true so nothing that
    # keeps state on /home starts until images are loaded and data is verified.
    orgm.server.bootstrap = false;

    # No Codeman hub here since 2026-12-21: the only hub is lenovo (docs/hosts-roles.md).
    # The nginx and ACME of the public sites live in services.nix and do not need it.
    services.orgm-agents = {
      enable = false;
      dns.manage = false;
      domain = "orgm-server.or-gm.com";
      description = "La página web y los backups";
      settings.CODEMAN_NEW_SESSION_AGENTS = "codex,claude,pi";
    };

    # Its tailnet name is `orgm`: login-orgm.or-gm.com (should app-login ever run here).
    orgm.appLogin.name = "orgm";

    system.nixos.label = "orgm-server";
    systemd.defaultUnit = "multi-user.target";

    # The OS host name is orgm-server (the repo uses `orgm`/`osmar` for the desktop),
    # but the Tailscale node must stay `orgm` / 100.100.134.21. The install copies the
    # old identity to /var/lib/tailscale (nixos-anywhere --extra-files) and the name is
    # pinned explicitly.
    services.tailscale.extraSetFlags = [ "--hostname=orgm" ];
    services.tailscale.extraUpFlags = lib.mkDefault [ "--ssh" ];

    boot.loader.systemd-boot.configurationLimit = 5;
    # HP firmware keeps the EFI entry created at install; fall back to removable path.
    boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
    boot.loader.grub.efiInstallAsRemovable = false;

    # Docker restores existing containers before the Compose units run.
    # Wait for /home so their bind mounts use the data disk.
    systemd.services.docker.unitConfig.RequiresMountsFor = [ "/home" ];

    # Docker (not Podman): the stacks being moved are Compose projects.
    virtualisation.docker = {
      enable = true;
      autoPrune.enable = false; # never prune volumes automatically
      daemon.settings = {
        log-driver = "json-file";
        log-opts = {
          max-size = "10m";
          max-file = "3";
        };
        # Images built/pulled stay on the SSD; durable data lives under /home.
        data-root = "/var/lib/docker";
      };
    };
    # Docker access, plus this PC's SSH key: ~/.ssh/authorized_keys on /home keeps every
    # existing key working (sshd reads it by default), but if /home failed to mount this
    # is the way back in.
    users.users.${userName} = {
      extraGroups = [ "docker" ];
      openssh.authorizedKeys.keys = [
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQD3E7OGvfciRdntcDX3SpWlnu5pBw+RycYPIQO4a7h6Zz5WeUc8gB2YbUXZPdQFTVbvjZnAjMqQGhi89GG3K+xlbAZyXl69fL8+75dbicbzygPK3UJi/57zEIANp1u1EF3+w5WBXBXkIKBUbu5IsNAClYr3jX/yQEl1MOZ+o1q1MwAGFS9eJNnyNEroN9cnoFKXmXIS1INKSoPjDL4CE0dWaenQySkNGJY7gRe3w+/YMR4B6vx5G4JfuRBoegF/O0+x7aEPN2RL1MCNzZ6LAM9KwIC72BVyIW1lDsUv6+UzN/S0LGrAV11KcxaEDFtnenX7L5o2i04jd8BAxZLlDvuz4802qIfiHqC8Q/ez9LNIdXLFTPMe04u6HOSxgJVP3Mfh31ZjVmRKUn93oUQwQYmyAq4TvtyNmGQVDOMLboQsU48lMx4k8HObGm4SuUbLNkIOVqnnnax+XhOuylPou9lV77Wtonxj2lgbKufvbnULIdp5+TXPGGPl/+/mLvKCvKoETGFEkQx7hTJg3rwbt/wcpVLyp3lfzKZQt84cD42qQW1bK4/3C4DDZLZ8XVmSVucM8PEFKPE5uSubF6j1tN/J8CFnhvGGgjRihX8GVhL8UbiVeutTowf/eooQsx2/tymWMF6F3nHXOi4qODR6JI26eMLDBfK0wThHMsFYxJnYaQ== osmarg@orgm"
      ];
    };

    environment.systemPackages = with pkgs; [
      docker-compose
      lazydocker
      ncdu
      duf
      smartmontools
      lm_sensors
    ];

    services.smartd.enable = true;
    services.fail2ban = {
      enable = true;
      maxretry = 5;
      bantime = "1h";
      bantime-increment.enable = true;
    };

    networking.firewall = {
      enable = true;
      allowedTCPPorts = [ 22 ];
      checkReversePath = "loose";
      # Tailscale peers may reach every private service.
      trustedInterfaces = [ "tailscale0" ];
      # LAN-only services.
      interfaces.eno1 = {
        allowedTCPPorts = [ 53 80 443 2283 8096 5000 445 139 ];
        allowedUDPPorts = [ 53 7359 137 138 ];
      };
    };
  };
}
