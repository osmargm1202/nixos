# Weekly pull backup of the Nextcloud server (Ubuntu, Tailscale 100.89.45.64) into
# ~/orgm, replacing the manual `nohup rsync`. Fridays 03:00 (server time, AST).
#
# - Mirror per source with rsync over SSH (key ~/.ssh/id_rsa, no agent needed).
# - Files deleted or overwritten at the source are NOT lost: they are moved to
#   ~/orgm-deleted/<date>/ and pruned after `keepDays`.
# - Connects as root@nextcloud (key-only) so www-data files are readable: this includes
#   /var/www/nextcloud (config.php + data/ with every user's folder).
# - --fake-super keeps the original owner/group/mode in xattrs even though the
#   receiver runs as an unprivileged user, so a restore can reproduce them.
# - The Nextcloud PostgreSQL database is dumped every run to ~/orgm-db (last
#   `keepDumps` kept). Files and dump are taken live, not in maintenance mode.
{ pkgs, lib, ... }:
let
  user = "osmarg";
  home = "/home/${user}";
  remote = "root@100.89.45.64";
  dest = "${home}/orgm";
  trash = "${home}/orgm-deleted";
  keepDays = 30;
  keepDumps = 5;
  dbDir = "${home}/orgm-db";

  # remote path -> folder under ~/orgm (same layout the manual copies already use).
  sources = {
    Adm = "/var/www/Adm/";
    DIST = "/var/www/DIST/";
    Proyectos = "/var/www/Proyectos/";
    nextcloud = "/var/www/nextcloud/";
    clouddrive = "/home/clouddrive/";
  };

  script = pkgs.writeShellScript "backup-nextcloud" ''
    set -u
    export PATH=${lib.makeBinPath [ pkgs.rsync pkgs.openssh pkgs.coreutils pkgs.findutils ]}
    stamp=$(date +%F)
    ssh_cmd="ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=30 -i ${home}/.ssh/id_rsa"
    worst=0

    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: path: ''
        echo "== ${name}: ${remote}:${path}"
        mkdir -p "${dest}/${name}" "${trash}/$stamp/${name}"
        rsync -aH --fake-super --delete-delay --partial --numeric-ids \
          --backup --backup-dir="${trash}/$stamp/${name}" \
          --info=stats1 -e "$ssh_cmd" \
          "${remote}:${path}" "${dest}/${name}/"
        rc=$?
        # 23/24: some files unreadable or vanished while copying (e.g. nextcloud/config
        # is owned by www-data). Reported, not fatal.
        case $rc in
          0) ;;
          23|24) echo "WARNING: ${name} finished with rsync code $rc"; [ $worst -eq 0 ] && worst=$rc ;;
          *) echo "ERROR: ${name} failed with rsync code $rc"; worst=$rc ;;
        esac
      '') sources
    )}

    echo "== database nextcloud"
    mkdir -p "${dbDir}"
    if $ssh_cmd ${remote} "su postgres -s /bin/sh -c 'pg_dump -Fc nextcloud'" > "${dbDir}/nextcloud-$stamp.dump.part"; then
      mv "${dbDir}/nextcloud-$stamp.dump.part" "${dbDir}/nextcloud-$stamp.dump"
      ls -1t "${dbDir}"/nextcloud-*.dump | tail -n +$((${toString keepDumps} + 1)) | xargs -r rm -f
    else
      echo "ERROR: pg_dump failed"; rm -f "${dbDir}/nextcloud-$stamp.dump.part"; worst=1
    fi

    # Drop empty dated folders and prune old deleted-file snapshots.
    find "${trash}" -mindepth 1 -type d -empty -delete 2>/dev/null || true
    find "${trash}" -mindepth 1 -maxdepth 1 -type d -mtime +${toString keepDays} -exec rm -rf {} + 2>/dev/null || true

    date -Is > "${dest}/.last-backup"
    echo "$worst" > "${dest}/.last-backup-status"
    case $worst in 0|23|24) exit 0 ;; *) exit "$worst" ;; esac
  '';
in
{
  systemd.services.backup-nextcloud = {
    description = "Weekly backup of the Nextcloud server into ~/orgm";
    after = [ "network-online.target" "tailscaled.service" ];
    wants = [ "network-online.target" ];
    unitConfig.RequiresMountsFor = [ "/home" ];
    serviceConfig = {
      Type = "oneshot";
      User = user;
      ExecStart = script;
      Nice = 15;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "12h";
    };
  };

  systemd.timers.backup-nextcloud = {
    description = "Friday 03:00 Nextcloud backup";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Fri *-*-* 03:00:00";
      Persistent = true; # run at boot if the server was off on Friday
      RandomizedDelaySec = "10m";
    };
  };
}

# Restore: copy ~/orgm/nextcloud back with `rsync --fake-super` from a root shell on the
# target (xattrs become real owners), `pg_restore -c -d nextcloud` the newest dump, then
# `sudo -u www-data php occ maintenance:data-fingerprint`.
