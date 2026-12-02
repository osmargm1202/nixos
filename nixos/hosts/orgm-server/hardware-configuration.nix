# HP EliteDesk 800 G3 TWR (i5-6600, Intel I219-LM, HD Graphics 530).
# Written by hand from the running Arch host; nixos-anywhere regenerates a
# verified copy with `--generate-hardware-config nixos-generate-config <path>`.
{ config, lib, modulesPath, ... }:
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ "xhci_pci" "ahci" "usb_storage" "sd_mod" ];
  boot.kernelModules = [ "kvm-intel" ];
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # Existing ext4 data disk (sdb1, label-less). `nofail` keeps SSH reachable if
  # the disk is missing; services that need it declare RequiresMountsFor=/home.
  fileSystems."/home" = {
    device = "/dev/disk/by-uuid/f163729b-15c2-4199-9749-6bdfe503afc8";
    fsType = "ext4";
    options = [ "nofail" "x-systemd.device-timeout=30s" ];
  };

  zramSwap.enable = true;
}
