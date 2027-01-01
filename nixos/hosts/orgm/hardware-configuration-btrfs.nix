# Hand-maintained hardware file for the btrfs reinstall (`osmar-btrfs`). The system
# filesystems (/, /home, /nix, /var/log, /boot, swap file) come from disk.nix (disko);
# only the cold-storage HDD and the games SSD are declared here. Do not use --generate-hardware-config.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  services.xserver.xkb = {
    layout = "us,latam";
    variant = "altgr-intl,";
    options = "grp:ctrl_space_toggle";
  };

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "nvme"
    "usb_storage"
    "usbhid"
    "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.extraModulePackages = [ ];

  # HDD de archivo frío (WD 500 GB, btrfs). nofail: arranca aunque el disco no esté.
  fileSystems."/home/osmarg/Archivo" = {
    device = "/dev/disk/by-uuid/61bbb736-3928-4393-bb13-3ad7462a7409";
    fsType = "btrfs";
    options = [
      "compress=zstd:3"
      "noatime"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # SSD SATA de juegos (P3-512, btrfs): ROMs, juegos ligeros y una biblioteca de Steam.
  # El punto de montaje vacío lleva `chattr +i` para que nada se escriba en el NVMe si falta.
  fileSystems."/home/osmarg/Games/SSD" = {
    device = "/dev/disk/by-uuid/41b9924f-27ef-424f-865d-3af0f5833533";
    fsType = "btrfs";
    options = [
      "compress=zstd:1"
      "noatime"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # System sops reads its age key from /home/osmarg/.config/sops during activation, which
  # runs in the initrd: without /home there, /run/secrets stays empty and ACME fails at boot.
  fileSystems."/home".neededForBoot = true;

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

}
