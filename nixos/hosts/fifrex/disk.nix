# Layout of the system SSD only (ADATA SU630, 223 GB). The external WD disk
# (/mnt/storage, NTFS) is NEVER declared here: disko only touches the devices
# listed below, so an install cannot format it. It is mounted from default.nix.
#
# The EliteBook 8570p boots in legacy BIOS mode: GPT with a BIOS boot partition
# (EF02) for GRUB. One btrfs filesystem with a subvolume per mount, so the system,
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
      type = "gpt";
      partitions = {
        boot = {
          size = "1M";
          type = "EF02";
          # The 8570p BIOS answers "Boot Device Not Found" for a GPT disk whose
          # protective MBR has no active partition: add a hybrid MBR entry marked
          # bootable so legacy BIOS hands control to GRUB's boot.img.
          hybrid = {
            mbrPartitionType = "0x83";
            mbrBootableFlag = true;
          };
        };
        root = {
          size = "100%";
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
        };
      };
    };
  };
}
