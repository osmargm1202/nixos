# macbook13: MacBookPro14,1 (2017 13", i5-7360U, 8 GB, 128 GB NVMe, Intel Iris 640).
# Phase A (now): desktop test with the personal "osmarg" profile shared by x13/envy/osmar.
# Phase B (later): unattended server for the light orgm services; see README.md.
{ config, lib, pkgs, inputs, userName, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disk.nix
    ../../profiles/multi-desktop.nix
    ../../profiles/hyprland/hyprland.nix
    ../../profiles/i3/light-session.nix
    ../../profiles/usb-audio-monitor-mute.nix
    ../x13/webapps.nix
    ../../hardware/gpu/intel.nix
    ../../hardware/snd-hda-macbookpro.nix
    ../../apps/deskflow.nix
    ../../apps/tailscale-authkey.nix
  ];

  options.orgm.macbook13.internalDisplay = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Whether the internal Retina panel is used. It currently goes black after a
      while, so it is disabled at boot (video=eDP-1:d) and the external monitor is
      the only output. Set to true after the screen is replaced.
    '';
  };

  options.orgm.macbook13.clockScreen = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Use the (partly damaged) internal panel as an isolated clock screen: it stays
      enabled at boot but is not part of the desktop. The compositor layers
      (dotfiles/config/hosts/macbook13) park it 20000 px away from the external
      monitor, so the pointer cannot reach it, and run peaclock there.
    '';
  };

  config = {
    orgm.i3LightSession.enable = true;
    orgm.personalDesktop.enable = true;

    # Stock kernel: fully cached, and applespi (keyboard/touchpad), applesmc and
    # brcmfmac are in-tree. The shared Zen pin is not needed here.
    boot.kernelPackages = lib.mkForce pkgs.linuxPackages;
    boot.initrd.kernelModules = [ "i915" ];

    # Apple firmware supplies no BGRT image: keep the shared bgrt theme and give
    # it an Apple logo as the fallback (same approach as the thinkpad11e host).
    boot.plymouth = {
      theme = lib.mkForce "apple-bgrt";
      themePackages = [
        (pkgs.callPackage ../../packages/plymouth-apple.nix {
          logo = config.boot.plymouth.logo;
        })
      ];
    };
    boot.loader.timeout = lib.mkForce 1;
    boot.kernelParams =
      # Deep (S3) suspend never resumes on this MacBookPro14,1: the log ends at
      # "PM: suspend entry (deep)" and only a hard power-off recovers it.
      [
        "mem_sleep_default=s2idle"
        # The Apple NVMe does not come back from D3/APST low power states: btrfs
        # then reports I/O errors on screen after resume (scrub is clean).
        "nvme.noacpi=1"
        "nvme_core.default_ps_max_latency_us=0"
      ]
      ++ lib.optional (
        !config.orgm.macbook13.internalDisplay && !config.orgm.macbook13.clockScreen
      ) "video=eDP-1:d";

    environment.systemPackages = lib.optional config.orgm.macbook13.clockScreen pkgs.peaclock;

    # Wi-Fi (BCM4350 brcmfmac) and Bluetooth firmware come from linux-firmware.
    hardware.enableRedistributableFirmware = true;
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };

    # GUI on the GPU: Mesa iris (OpenGL/Vulkan) for the compositors and VA-API
    # (iHD, Gen9+) for video decode, so nothing falls back to llvmpipe on the CPU.
    hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
    environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

    # FaceTime HD camera (Broadcom 14e4:1570). The driver is cached; the firmware is
    # unfree and is extracted from Apple's OS X update at build time.
    hardware.facetimehd.enable = true;

    # 2c/4t 15 W laptop: keep it cool and let the fans follow the SMC sensors.
    services.thermald.enable = true;
    services.mbpfan.enable = true;
    zramSwap.enable = true;

    # No sleep state resumes on this MacBookPro14,1 (deep S3 and s2idle, with and
    # without nvme.noacpi): the machine stays dead and btrfs shows I/O errors, so
    # only a hard power-off recovers it. Refuse suspend/hibernate outright so the
    # idle handlers of GNOME, hypridle, swayidle and i3 cannot trigger it.
    systemd.sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
      AllowSuspendThenHibernate = "no";
      AllowHybridSleep = "no";
    };

    # With the internal panel off, closing the lid must not suspend the machine.
    services.logind.settings.Login = lib.mkIf (!config.orgm.macbook13.internalDisplay) {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
    };

    services.gnome.gnome-online-accounts.enable = true;
    xdg.mime.defaultApplications."inode/directory" = lib.mkOverride 40 [ "org.gnome.Nautilus.desktop" ];

    # Tailscale node name. Joins unattended with the sops auth key once
    # secrets/shared/tailscale.yaml exists (see apps/tailscale-authkey.nix).
    orgm.tailscale.authKey.enable = true;
    services.tailscale.extraSetFlags = [ "--hostname=macbook13" ];
    services.tailscale.extraUpFlags = [ "--hostname=macbook13" ];

    users.users.${userName}.openssh.authorizedKeys.keys = [ (builtins.readFile ./authorized_keys) ];
    # Set the account password privately at install time, never in the repo.
    users.mutableUsers = true;
    services.openssh.settings.PermitRootLogin = lib.mkForce "no";
  };
}
