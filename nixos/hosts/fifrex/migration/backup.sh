#!/usr/bin/env bash
# Run AS ROOT on the old Arch host (fifrex) before the install. Backs up /home and the host
# identity to the external WD disk (the only disk that survives the install) and verifies it.
#   sudo bash backup.sh            hot copy (containers running; for a first safety copy)
#   sudo bash backup.sh --final    stops every container first (consistent databases)
set -euo pipefail
DEST=/mnt/storage/backup-fifrex-$(date +%F)
FINAL=0; [[ ${1:-} == --final ]] && FINAL=1
mountpoint -q /mnt/storage || { echo "/mnt/storage is not mounted" >&2; exit 1; }
mkdir -p "$DEST"; cd "$DEST"
# tar exits 1 for 'file changed as we read it' / ignored sockets on a live system: not an error.
tarw() { tar "$@" || { local rc=$?; (( rc == 1 )) || exit $rc; }; }

# Logical dump of the bot database (restored into the native PostgreSQL after the install).
# Taken while the container still runs; the raw data dir is archived inside home.tar.zst too.
if docker ps --format '{{.Names}}' | grep -qx discord-dota-postgres; then
  docker exec discord-dota-postgres pg_dump -U dotabot --clean --if-exists dotabot | zstd -T0 -3 > dota-postgres.sql.zst
fi

if (( FINAL )); then
  docker ps -q | xargs -r docker stop -t 30
fi

# 1. /home: numeric owners and xattrs kept inside the archive (NTFS cannot store them).
#    Steam (82 GB of re-downloadable games) and caches are left out.
tarw --numeric-owner --xattrs --one-file-system -I 'zstd -T0 -3' -cpf home.tar.zst \
  --exclude='home/aj/.var/app/com.valvesoftware.Steam' \
  --exclude='home/aj/.cache' --exclude='home/aj/.npm' --exclude='home/aj/.cargo/registry' \
  --exclude='home/aj/go/pkg' --exclude='home/aj/.local/share/Trash' \
  -C / home

# 2. Identity and state that the install must keep (to be copied to the PC for --extra-files).
tarw --numeric-owner -I 'zstd -T0 -3' -cpf identity.tar.zst -C / \
  var/lib/tailscale etc/ssh/ssh_host_ed25519_key etc/ssh/ssh_host_ed25519_key.pub \
  etc/ssh/ssh_host_rsa_key etc/ssh/ssh_host_rsa_key.pub \
  var/lib/samba/private/passdb.tdb var/lib/samba/private/secrets.tdb 2>/dev/null || true
tarw --numeric-owner -I 'zstd -T0 -3' -cpf etc.tar.zst -C / etc

# 3. Docker images and named volumes (minio/minio no longer exists on Docker Hub).
docker images --format '{{.Repository}}:{{.Tag}}' | grep -v '<none>' | sort -u > images.txt
docker save $(grep -E 'dota|orgm|minio|postgres:16-alpine|feedcord' images.txt) | zstd -T0 -3 > images.tar.zst
# Every named/anonymous volume is archived (only the Immich model cache is skipped: it is
# re-downloadable). The old anonymous postgres volumes are orphans kept just in case.
for v in $(ls /var/lib/docker/volumes | grep -v -e '^metadata.db$' -e '^backingFsBlockDev$' -e '^immich_model-cache$'); do
  tarw -I 'zstd -T0 -3' -cpf "volume-${v:0:24}.tar.zst" -C /var/lib/docker/volumes "$v"
done
docker volume ls > volumes.txt
docker ps -a --format '{{.Names}}\t{{.Image}}\t{{.Status}}' > containers.txt

# 4. Verify: archives readable, checksums recorded.
shopt -s nullglob
for f in *.tar.zst; do zstd -tq "$f" && tar -I zstd -tf "$f" > /dev/null; done
for f in *.sql.zst; do zstd -tq "$f"; done
sha256sum *.zst > SHA256SUMS
chown -R 1000:1000 "$DEST"; chmod 600 "$DEST"/*
ls -lh "$DEST"; echo "Backup OK in $DEST (final=$FINAL)"
