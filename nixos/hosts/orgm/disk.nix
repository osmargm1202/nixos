# Layout of osmar's system NVMe only (WD_BLACK SN770 1 TB), used by the `osmar-btrfs`
# configuration for the planned reinstall (see RESTORE.md in this directory).
# The cold-storage HDD (label `archivo`) is NEVER declared here: disko only touches the
# devices listed below, so an install cannot format it. It is mounted from
# hardware-configuration-btrfs.nix by UUID with `nofail`.
#
# One btrfs with a subvolume per mount, so the system, /home, the Nix store, logs and
# the swap file can be snapshotted or replaced independently. Referenced by its stable
# by-id path because /dev/nvmeXnY order can change in the installer.
{ inputs, ... }:
let
  opts = [
    "compress=zstd"
    "noatime"
  ];
in
{
  imports = [ inputs.disko.nixosModules.disko ];

  disko.devices.disk.system = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-WD_BLACK_SN770_1TB_22121P800756";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "2G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [
              "fmask=0077"
              "dmask=0077"
            ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "-f"
              "-L"
              "osmar"
            ];
            subvolumes = {
              "@" = {
                mountpoint = "/";
                mountOptions = opts;
              };
              "@home" = {
                mountpoint = "/home";
                mountOptions = opts;
              };
              "@nix" = {
                mountpoint = "/nix";
                mountOptions = opts;
              };
              "@log" = {
                mountpoint = "/var/log";
                mountOptions = opts;
              };
              "@swap" = {
                mountpoint = "/.swap";
                swap.swapfile.size = "8G";
              };
            };
          };
        };
      };
    };
  };
}
