# Preserve the boot/Wi-Fi combination already running successfully on Jarq.
# Kept separate from base.nix so the personal desktop's pending work is untouched.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ ../../apps/bomba.nix ./multimedia-wifi.nix ./home-assistant.nix ];

  # Remove the forwarding table created outside NixOS by the old Android TV service.
  networking.nftables.extraDeletions = ''
    table ip orgm-androidtv
    delete table ip orgm-androidtv
  '';
  orgm.bomba = {
    enable = true;
    proxy = true;
  };
  # UxPlay's system-bus connections exhausted dbus-broker's shared quota for
  # media, cutting off the power menu from logind. Use the reference daemon's
  # per-connection queue limits so an unread AirPlay queue stays local.
  services.dbus.implementation = "dbus";
  boot.kernelPackages =
    inputs.nixpkgs-zen70.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_zen;
  # 26.11's module aggregator merges a modules.cer that this older pinned kernel
  # never produced, so the module tree fails to build. Use the aggregator of the
  # same pin as the kernel; the kernel and the wl Wi-Fi driver stay untouched.
  nixpkgs.overlays = [
    (final: prev: {
      inherit (inputs.nixpkgs-zen70.legacyPackages.${prev.stdenv.hostPlatform.system}) aggregateModules;
    })
  ];
  # Hibernate resumes from the swap partition. This role replaces
  # boot.kernelParams below, so resume= has to be repeated there explicitly.
  boot.resumeDevice = "/dev/disk/by-uuid/96b4b791-2d81-4a2e-b3bb-ba1d1e905382";
  # This role replaces the inherited parameters, including Plymouth's splash.
  # Keep the hardware workarounds and explicitly restore the graphical boot.
  boot.kernelParams = lib.mkForce [
    "quiet"
    "splash"
    "loglevel=3"
    "udev.log_level=3"
    "rd.udev.log_level=3"
    "intel_iommu=off"
    "iommu=soft"
    "intremap=off"
    "module_blacklist=i2c_designware_platform,i2c_designware_core"
    "lsm=landlock,yama,bpf"
    "resume=${config.boot.resumeDevice}"
  ];
  orgm.jarq.wifi.experimental.enable = true;
  orgm.multimedia.exposure = "tailscale";
  orgm.multimedia.tailnetAddress = "100.122.22.48";
  orgm.multimedia.lanAddress = "10.0.0.98";
  orgm.multimedia.tls = true;
  orgm.multimedia.trustedTailnetDevices = {
    osmar = "100.94.177.77";
    osmar-windows = "100.97.77.10";
    osmar-integ = "100.80.117.64";
    orgm = "100.100.134.21";
    lenovo = "100.112.28.88";
    lenovo-windows = "100.82.81.79";
    envy = "100.73.102.38";
    x13 = "100.112.66.37";
    macbook13 = "100.116.128.87";
    iphone-15 = "100.73.59.3";
  };
  orgm.multimedia.airplayName = "ORGM Jarq";
  orgm.multimedia.airplayNetworks = [ "10.0.0.0/24" ];
  orgm.multimedia.sunshinePeers = {
    tailscale0 = "100.94.177.77";
    wlp2s0 = "10.0.0.8";
  };
  hardware.graphics.extraPackages = lib.mkDefault [ pkgs.intel-media-driver ];
  hardware.graphics.extraPackages32 = lib.mkDefault [ pkgs.pkgsi686Linux.intel-media-driver ];
}
