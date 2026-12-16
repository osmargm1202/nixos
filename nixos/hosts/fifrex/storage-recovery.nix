# Watchdog for the external WD disk (NTFS, /mnt/storage). When the USB disk drops and comes
# back (or is plugged in later), it removes the stale mount, mounts it again, checks real
# directory I/O and restarts the services that read the disk, so they never keep a dead
# mount. Ported from the Arch host (/usr/local/sbin/recover-storage); the script and its
# tests live in ./storage-recovery/.
{ config, lib, pkgs, ... }:
let
  cfg = config.orgm.storageRecovery;
  script = pkgs.writeTextFile {
    name = "recover-storage";
    executable = true;
    destination = "/bin/recover-storage";
    text = "#!${pkgs.python3}/bin/python3\n"
      + lib.removePrefix "#!/usr/bin/python3\n" (builtins.readFile ./storage-recovery/recover-storage.py);
  };
in
{
  options.orgm.storageRecovery = {
    enable = lib.mkEnableOption "external storage watchdog";
    uuid = lib.mkOption { type = lib.types.str; description = "Filesystem UUID of the external disk."; };
    target = lib.mkOption { type = lib.types.str; default = "/mnt/storage"; };
    units = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "systemd units that read the disk; stopped while it is gone, restarted after.";
    };
    containers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Docker containers that read the disk.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.storage-recovery = {
      description = "Recover disconnected external storage and its consumers";
      after = [ "systemd-udevd.service" ] ++ lib.optional (cfg.containers != [ ]) "docker.service";
      path = [ pkgs.systemd pkgs.util-linux ] ++ lib.optional (cfg.containers != [ ]) pkgs.docker;
      environment = {
        STORAGE_RECOVERY_UUID = cfg.uuid;
        STORAGE_RECOVERY_TARGET = cfg.target;
        STORAGE_RECOVERY_MOUNT_UNIT = "${lib.removePrefix "-" (builtins.replaceStrings [ "/" ] [ "-" ] cfg.target)}.mount";
        STORAGE_RECOVERY_UNITS = lib.concatStringsSep "," cfg.units;
        STORAGE_RECOVERY_CONTAINERS = lib.concatStringsSep "," cfg.containers;
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${script}/bin/recover-storage";
        TimeoutStartSec = "180s";
      };
    };
    systemd.timers.storage-recovery = {
      description = "Check external storage availability every 15 seconds";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "20s";
        OnUnitInactiveSec = "15s";
        AccuracySec = "1s";
        Unit = "storage-recovery.service";
      };
    };
    environment.systemPackages = [ script ];
  };
}
