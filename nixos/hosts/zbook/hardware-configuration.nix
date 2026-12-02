{ lib, modulesPath, pkgs, ... }:
let
  subvolumes = {
    "/" = "@";
    "/home" = "@home";
    "/nix" = "@nix";
    "/var/log" = "@log";
    "/.snapshots" = "@snapshots";
  };
in
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ../../hardware/gpu/intel.nix
  ];

  boot.initrd.availableKernelModules = [ "ahci" "xhci_pci" "usb_storage" "sd_mod" ];
  boot.initrd.kernelModules = [ "i915" ];
  boot.kernelModules = [ "kvm-intel" ];

  boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/a18e2cf2-aa07-460d-9a0a-22ea6da684d0";
  fileSystems = lib.mapAttrs (_: subvolume: {
    device = "/dev/mapper/cryptroot";
    fsType = "btrfs";
    options = [ "subvol=${subvolume}" "compress=zstd" "noatime" ];
  }) subvolumes // {
    "/boot" = {
      device = "/dev/disk/by-partuuid/cbc69fa0-6e39-4f25-9ad5-dc0a6a912c07";
      fsType = "vfat";
      options = [ "fmask=0077" "dmask=0077" ];
    };
  };

  hardware.graphics.extraPackages = [ pkgs.intel-vaapi-driver ];
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
