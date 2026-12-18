# Nightly /home backup to the external WD disk with restic.
#
# - Consistent source: a read-only btrfs snapshot of the @home subvolume, taken before the
#   run and deleted after it, so live databases/containers do not change mid-read.
# - The repository lives on the NTFS disk (/mnt/storage/restic-fifrex-home). The unit
#   requires that mount and asserts the repo exists, so a missing disk fails loudly and
#   never writes a "repo" into the root filesystem. Create it once with:
#     sudo restic -r /mnt/storage/restic-fifrex-home init --password-file /run/secrets/restic-home-password
# - The password is in secrets/shared/fifrex.yaml (restic-home-password). Keep a copy of
#   it outside this machine (Vaultwarden): without it the backup cannot be read.
{ config, pkgs, ... }:
let
  repo = "/mnt/storage/restic-fifrex-home";
  snap = "/home/.restic-snapshot";
in
{
  sops.secrets."restic-home-password" = {
    sopsFile = ../../../secrets/shared/fifrex.yaml;
    mode = "0400";
  };

  services.restic.backups.home = {
    repository = repo;
    passwordFile = config.sops.secrets."restic-home-password".path;
    initialize = false;
    paths = [ snap ];
    exclude = [
      "${snap}/*/.cache"
      "${snap}/*/.local/share/Trash"
      "${snap}/*/.local/state/nix"
      "${snap}/*/.npm"
      "${snap}/*/.bun/install/cache"
    ];
    extraBackupArgs = [ "--tag" "home" "--exclude-caches" ];
    pruneOpts = [ "--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6" ];
    timerConfig = {
      OnCalendar = "03:30";
      Persistent = true;
      RandomizedDelaySec = "20m";
    };
    backupPrepareCommand = ''
      if [ -d ${snap} ]; then ${pkgs.btrfs-progs}/bin/btrfs subvolume delete ${snap}; fi
      ${pkgs.btrfs-progs}/bin/btrfs subvolume snapshot -r /home ${snap}
    '';
    backupCleanupCommand = ''
      ${pkgs.btrfs-progs}/bin/btrfs subvolume delete ${snap}
    '';
  };

  systemd.services.restic-backups-home = {
    unitConfig = {
      RequiresMountsFor = "/mnt/storage";
      AssertPathExists = "${repo}/config";
    };
    serviceConfig = {
      Nice = 15;
      IOSchedulingClass = "idle";
    };
  };
}
