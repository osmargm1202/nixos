# Canonical systems select a default desktop per host.
let
  historical = import ./configurations-legacy.nix;
  personalWayland = ./nixos/profiles/niri/niri.nix;
  personalDesktop = ./nixos/profiles/personal-desktop-baseline.nix;
  singleBootGeneration = { lib, ... }: {
    boot.loader.systemd-boot.configurationLimit = lib.mkOverride 90 1;
  };
  jarqMultimedia = {
    role = "multimedia";
    hostName = "jarq";
    profileName = "multimedia";
    userName = "jarq";
    hardware = ./nixos/hosts/jarq/hardware-configuration.nix;
    extraModules = [ ./nixos/hosts/jarq/multimedia.nix ];
  };
in
{
  inherit (historical) profiles;
  aliases.orgm = "osmar";
  configurations = rec {
    thinkpad11e = {
      role = "desktop";
      hostName = "thinkpad11e";
      profileName = "i3";
      profile = ./nixos/profiles/i3/lightweight.nix;
      userName = "hm";
      hardware = ./nixos/hosts/thinkpad11e/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/thinkpad11e/default.nix ];
    };
    zbook = {
      role = "desktop";
      hostName = "zbook";
      profileName = "sway";
      profile = ./nixos/profiles/sway/sway.nix;
      userName = "hm";
      hardware = ./nixos/hosts/zbook/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/zbook/default.nix ];
    };
    x13 = {
      role = "desktop";
      hostName = "x13";
      profileName = "gnome";
      profile = ./nixos/hosts/x13/gnome.nix;
      userName = "osmarg";
      hardware = ./nixos/hosts/x13/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/x13/default.nix ./nixos/profiles/server-ssh-aliases.nix personalWayland personalDesktop singleBootGeneration ];
    };
    # MacBookPro14,1 as an unattended server (automations and administrative processes,
    # hub orgm.or-gm.com); see nixos/hosts/macbook13/README.md.
    macbook13 = {
      role = "terminal";
      hostName = "macbook13";
      userName = "osmarg";
      hardware = ./nixos/hosts/macbook13/hardware-configuration.nix;
      extraModules = [
        ./nixos/hosts/macbook13/server.nix
        # Lenovo's services handed over on 2026-12-09 (see nixos/hosts/macbook13/README.md).
        { orgm.macbook13.services.enable = true; }
      ];
    };
    # HP EliteBook 8570p as a server (Docker/services of the old Arch host `fifrex`).
    fifrex = {
      role = "terminal";
      hostName = "fifrex";
      userName = "osmarg";
      hardware = ./nixos/hosts/fifrex/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/fifrex/default.nix ];
    };
    # The phase A desktop test of the same machine (GNOME + Hyprland + i3), kept for reference.
    macbook13-desktop = {
      role = "desktop";
      hostName = "macbook13";
      profileName = "gnome";
      profile = ./nixos/hosts/macbook13/gnome.nix;
      userName = "osmarg";
      hardware = ./nixos/hosts/macbook13/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/macbook13/default.nix ];
    };
    # HP Elite x2 1012 G2 tablet (osmarg profile); Wi-Fi only, see its README.
    hpelite = {
      role = "desktop";
      hostName = "hpelite";
      profileName = "gnome";
      profile = ./nixos/hosts/hpelite/gnome.nix;
      userName = "osmarg";
      hardware = ./nixos/hosts/hpelite/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/hpelite/default.nix ];
    };
    envy = historical.configurations.envy // {
      extraModules = historical.configurations.envy.extraModules ++ [
        ./nixos/profiles/server-ssh-aliases.nix
        ./nixos/profiles/multi-desktop.nix
        ./nixos/profiles/gnome.nix
        ./nixos/profiles/hyprland/hyprland.nix
        ./nixos/hosts/envy/gnome.nix
        personalWayland
        personalDesktop
        singleBootGeneration
      ];
    };
    lenovo = historical.configurations.lenovo-ryoku;
    lenovo-server = {
      role = "terminal";
      hostName = "lenovo";
      userName = "osmarg";
      hardware = ./nixos/hosts/lenovo/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/lenovo/server.nix ];
    };
    # Home server (HP EliteDesk): replaces the Arch host reachable as `orgm`.
    orgm-server = {
      role = "terminal";
      hostName = "orgm-server";
      profileName = "terminal";
      userName = "osmarg";
      hardware = ./nixos/hosts/orgm-server/hardware-configuration.nix;
      extraModules = [ ./nixos/hosts/orgm-server/default.nix ];
    };
    # btrfs subvolumes declared by disko (nixos/hosts/orgm/disk.nix), reinstalled 2026-12-31.
    osmar = historical.configurations.orgm-hyprland // {
      hostName = "osmar";
      hardware = ./nixos/hosts/orgm/hardware-configuration-btrfs.nix;
      extraModules = historical.configurations.orgm-hyprland.extraModules ++ [
        ./nixos/hosts/orgm/disk.nix
        # x13 drives reinstalls over SSH; without this key the first boot is unreachable.
        { users.users.osmarg.openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHIaWnTcqaZAzKZc1xUw5SQ3leR7Tow6ZI+A5plkBoig osmarg@x13" ]; }
        ./nixos/profiles/server-ssh-aliases.nix
        ./nixos/profiles/multi-desktop.nix
        ./nixos/profiles/gnome.nix
        ./nixos/profiles/gnome/shortcuts.nix
        ./nixos/profiles/gnome/login-background.nix
        personalWayland
        personalDesktop
        singleBootGeneration
        { orgm.personalDesktop.enable = true; }
        # The zen 7.0.10 pin from the NVIDIA module no longer builds its module tree
        # on 26.11 ("modules.cer" missing): use the stable 6.18 kernel of 26.11 here.
        ({ lib, pkgs, ... }: { boot.kernelPackages = lib.mkForce pkgs.linuxPackages; })
      ];
    };
    # Name used by the reinstall runbook (nixos/hosts/orgm/RESTORE.md); same system.
    osmar-btrfs = osmar;
    orgm-ryoku = historical.configurations.orgm-ryoku // {
      hostName = "osmar";
      hardware = ./nixos/hosts/orgm/hardware-configuration-btrfs.nix;
      extraModules = historical.configurations.orgm-ryoku.extraModules ++ [
        ./nixos/hosts/orgm/disk.nix
        { orgm.personalDesktop.enable = true; }
      ];
    };
    ero = historical.configurations.ero-i3;
    jarq = jarqMultimedia;
    jarq-multimedia = jarqMultimedia;
  };
}
