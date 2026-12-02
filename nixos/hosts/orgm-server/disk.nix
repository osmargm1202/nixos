# Layout of the system SSD only. The 3 TB data disk (sdb, /home) is NEVER
# declared here: disko only touches the devices listed below, so formatting
# during a remote install cannot reach it. /home is mounted by UUID in
# hardware-configuration.nix.
#
# Referenced by its stable by-id path because /dev/sdX order can change after
# kexec into the installer.
{ ... }:
{
  disko.devices.disk.system = {
    type = "disk";
    device = "/dev/disk/by-id/ata-SSD_256GB_YS20240305158709";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
