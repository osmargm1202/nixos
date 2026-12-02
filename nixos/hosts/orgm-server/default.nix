# orgm-server: replaces the Arch Linux host reachable on Tailscale as `orgm`.
# Built by the `terminal` role (same shell/tmux/AI-agent/Syncthing user setup as
# every other host); this file adds only server concerns. See README.md for the
# remote install (nixos-anywhere) and the data cutover.
{ config, lib, pkgs, inputs, userName, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disk.nix
    ./services.nix
    ./stacks.nix
    ../../tmux
    ../../apps/sops.nix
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
    users.users.${userName}.extraGroups = [ "docker" ];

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
        allowedTCPPorts = [ 53 80 2283 8096 5000 445 139 ];
        allowedUDPPorts = [ 53 7359 137 138 ];
      };
    };
  };
}
