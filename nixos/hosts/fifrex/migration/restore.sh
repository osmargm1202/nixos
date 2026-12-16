#!/usr/bin/env bash
# Run AS ROOT on the new NixOS fifrex, right after the install, to bring the old data back from
# the backup on the WD disk. Safe to re-run (it only copies; it never deletes the backup).
#   sudo BK=/mnt/storage/backup-fifrex-YYYY-MM-DD bash restore.sh
# Old Arch layout: aj = uid/gid 1000. New: aj = 1001/1001 (osmarg owns 1000), group storage 1500.
set -euo pipefail
BK=${BK:?set BK to the backup directory on /mnt/storage}
cd "$BK"
sha256sum -c SHA256SUMS --quiet
mountpoint -q /mnt/storage

echo "== /home/aj (uid 1000 -> 1001)"
# --numeric-owner keeps the old ids; Steam and caches were never archived.
tar -I zstd --numeric-owner --xattrs -xpf home.tar.zst -C / home/aj
find /home/aj -xdev -user 1000 -print0 | xargs -0 -r chown -h --from=1000 1001
find /home/aj -xdev -group 1000 -print0 | xargs -0 -r chown -h --from=:1000 :1001
chown aj:aj /home/aj

echo "== docker images"
systemctl start docker
zstd -dc images.tar.zst | docker load
chown -R aj:aj /home/aj/notification-events 2>/dev/null || install -d -o aj -g aj /home/aj/notification-events

# The new images mail through Resend (key rendered by sops); SMTP_* in the old .env files are ignored.
grep -q '^LOGS_DIR=' /home/aj/orgmdns/.env || echo 'LOGS_DIR=/app/logs' >> /home/aj/orgmdns/.env
install -d -o aj -g aj /home/aj/orgmdns/logs /home/aj/fifrexserver/state /home/aj/fifrexserver/logs

echo "== qBittorrent (config + data under /var/lib/qBittorrent)"
systemctl stop qbittorrent || true
Q=/home/aj/qbittorrent/appdata/qBittorrent
install -d -o aj -g storage -m 750 /var/lib/qBittorrent/qBittorrent/config /var/lib/qBittorrent/qBittorrent/data
cp -a "$Q"/qBittorrent.conf "$Q"/categories.json "$Q"/watched_folders.json /var/lib/qBittorrent/qBittorrent/config/ 2>/dev/null || true
for d in BT_backup GeoDB rss logs; do [[ -e $Q/$d ]] && cp -a "$Q/$d" /var/lib/qBittorrent/qBittorrent/data/; done
[[ -e $Q/qBittorrent-data.conf ]] && cp -a "$Q/qBittorrent-data.conf" /var/lib/qBittorrent/qBittorrent/data/
# The container saw /downloads and /mnt/wd-elements; the host path is /mnt/storage/Torrent.
sed -i -e 's#^Downloads\\SavePath=.*#Downloads\\SavePath=/mnt/storage/Torrent/#' \
       -e 's#/mnt/wd-elements/#/mnt/storage/#g' -e 's#=/downloads/#=/mnt/storage/Torrent/#g' \
       /var/lib/qBittorrent/qBittorrent/config/qBittorrent.conf
chown -R aj:storage /var/lib/qBittorrent
systemctl start qbittorrent

echo "== Uptime Kuma"
systemctl stop uptime-kuma || true
K=/var/lib/private/uptime-kuma
install -d -m 700 "$K"
cp -a /home/aj/uptime-kuma/data/. "$K"/
chown -R --reference=/var/lib/private "$K" 2>/dev/null || true
systemctl start uptime-kuma

echo "== File Browser"
systemctl stop filebrowser || true
install -d -o aj -g aj /var/lib/filebrowser
cp -a /home/aj/filebrowser/database/filebrowser.db /var/lib/filebrowser/filebrowser.db
chown -R aj:aj /var/lib/filebrowser
systemctl start filebrowser || true

echo "== Dota bot: PostgreSQL dump + JSON state"
systemctl stop dota-discord-bot || true
zstd -dc dota-postgres.sql.zst | sudo -u dotabot psql -v ON_ERROR_STOP=0 -q -d dotabot > /dev/null
[[ -d /home/aj/discord-dota/data ]] && cp -a /home/aj/discord-dota/data/. /var/lib/dota-bot/data/
chown -R dotabot:dotabot /var/lib/dota-bot
systemctl start dota-discord-bot

echo "== stacks"
systemctl restart stack-orgmdns stack-orgmserver stack-discord-dota stack-discord-dota-web stack-feedcord || true
echo "restore done"
