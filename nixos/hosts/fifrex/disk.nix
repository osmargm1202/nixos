# Layout of the system SSD only (ADATA SU630, 223 GB). The external WD disk
# (/mnt/storage, NTFS) is NEVER declared here: disko only touches the devices
# listed below, so an install cannot format it. It is mounted from default.nix.
#
# The EliteBook 8570p stays in legacy BIOS mode: MBR (msdos) with GRUB in the gap. One btrfs filesystem with a subvolume per mount, so the system,
# /home, the Nix store, the logs and the swap file are separate and can be
# snapshotted or replaced independently. Referenced by its stable by-id path because
# /dev/sdX order can change after kexec into the installer.
{ ... }:
let
  opts = [ "compress=zstd" "noatime" ];
in
{
  disko.devices.disk.system = {
    type = "disk";
    device = "/dev/disk/by-id/ata-ADATA_SU630_7K1120022994";
    content = {
      # Legacy BIOS + MBR: the 8570p stays in legacy mode (GPT without an active
      # protective-MBR entry gave "Boot Device Not Found"). GRUB's core image lives in
      # the 1 MiB gap before the first partition; the root partition is the active one.
      type = "table";
      format = "msdos";
      partitions = [
        {
          name = "root";
          start = "1MiB";
          end = "100%";
          bootable = true;
          content = {
            type = "btrfs";
            extraArgs = [ "-f" "-L" "fifrex" ];
            subvolumes = {
              "@" = { mountpoint = "/"; mountOptions = opts; };
              "@home" = { mountpoint = "/home"; mountOptions = opts; };
              "@nix" = { mountpoint = "/nix"; mountOptions = opts; };
              "@log" = { mountpoint = "/var/log"; mountOptions = opts; };
              "@swap" = {
                mountpoint = "/.swap";
                swap.swapfile.size = "8G";
              };
            };
          };
        }
      ];
    };
  };
}
