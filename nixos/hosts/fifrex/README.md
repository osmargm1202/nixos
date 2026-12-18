# fifrex

Replaces the Arch Linux host `aj@server.fifrex.com` (Tailscale node `fifrex`,
100.67.39.12), an HP EliteBook 8570p (legacy BIOS, 15 GB RAM, 4 cores) used as a
home server. Flake output: `nixosConfigurations.fifrex` (role `terminal`). Playbook:
`docs/nixos-anywhere.md`; sibling case: `nixos/hosts/orgm-server/README.md`.

## Layout
- `disk.nix` — disko, **system SSD only** (`ata-ADATA_SU630_7K1120022994`): MBR (msdos) with the
  boot flag, because this HP's legacy BIOS does not boot GPT/UEFI variants; one btrfs with subvolumes `@` `/`, `@home` `/home`, `@nix` `/nix`,
  `@log` `/var/log`, `@swap` `/.swap` (8 GB swap file). zram swap on top.
  The external WD disk (NTFS UUID `EE4064E04064B0CF`, `/mnt/storage`) is not in disko, so
  an install cannot format it.
- `default.nix` — GRUB (BIOS), users `osmarg` (uid 1000) and `aj` (uid 1001, owner of the
  services' data, group `storage` for the NTFS disk), SSH, firewall, WD mount, Docker,
  Cloudflare Tunnel connector (token in `secrets/shared/cloudflared-fifrex.yaml`).
- `services.nix` — native: Jellyfin, qBittorrent, Uptime Kuma, File Browser, Pi-hole,
  Samba (share `WD`).
- `stacks.nix` + `server/stacks/fifrex-*.yaml` — containers that stay: `orgmdns`,
  `orgmserver` (private images, Resend digest), `discord-dota` (bot + PostgreSQL + MinIO),
  `discord-dota-web`, `feedcord`. Data under `/home/aj/...`; env files stay there (not in Git).
- `storage-recovery.nix` + `storage-recovery/` — the external-disk watchdog (see below).

## Access and blocker (firewall)
- SSH: **only over Tailscale** (`tailscale0` is trusted, no port is open elsewhere), keys only,
  no root, `AllowUsers osmarg aj`. Each user logs in with their own key.
- LAN (10.0.0.0/24, matched by *source* address, so traffic forwarded by the router from the
  Internet never matches): DNS 53, Jellyfin 8096/7359, Pi-hole page 8086, qBittorrent 8082,
  Samba. Nothing else. Container ports bind `127.0.0.1` (Docker bypasses the host firewall).
- Public web: Cloudflare Tunnel only (outbound).
- Passwords (temporary, development): set after install with `chpasswd`, never in Git.
  Only local/sudo use; SSH rejects passwords.
- Lockout risk: if Tailscale does not come up there is no network way in. Keep the
  `/var/lib/tailscale` identity in `--extra-files`; the fallback is the laptop's keyboard.

## External disk watchdog (`orgm.storageRecovery`)
`storage-recovery.timer` runs every 15 s. If the WD disk vanished and returns (or is plugged
in later) it drops the stale NTFS mount, mounts it again, proves directory I/O works and
restarts `smb`, `jellyfin` and `qbittorrent` (units that failed because the disk was missing
are restarted too). Refuses to touch a foreign or read-only mount. Tests:
`HELPER=recover-storage.py python3 -I test_recovery.py` in `storage-recovery/` (9 tests).
Check: `recover-storage --check`.

## Install (nixos-anywhere)
Same procedure as `docs/nixos-anywhere.md`; target `aj@server.fifrex.com` (public name, the
kexec installer has no Tailscale). Before: `migration/backup.sh --final` on the old host
(WD disk), `identity.tar.zst` → `--extra-files` (`var/lib/tailscale`, `etc/ssh` host keys,
Samba tdb, `var/lib/sops-nix/key.txt`). After: restore `home.tar.zst`, `chown` uid 1000 → 1001
for aj's files, `docker load` the images, move qBittorrent/Uptime Kuma/File Browser state
into `/var/lib`, change the tunnel ingress (Cloudflare API) from Docker names to
`127.0.0.1:<port>`, set passwords, reboot twice and check `systemctl --failed`.

## Backups
- `home-backup.nix`: nightly (03:30) restic backup of `/home` from a read-only btrfs
  snapshot to `/mnt/storage/restic-fifrex-home` (keep 7 daily, 4 weekly, 6 monthly). The
  unit fails loudly if the WD is not mounted. Password: sops key `restic-home-password`
  in `secrets/shared/fifrex.yaml`; keep a copy elsewhere, the repo is unreadable without it.
  Restore: `restic -r /mnt/storage/restic-fifrex-home restore latest --target /x`
  (paths are stored under `/home/.restic-snapshot/`).
- `migration/restore.sh` still needs, after restoring, `chown -R 65532:65532` on
  `/home/aj/notification-events` and `/home/aj/orgmdns/logs` (orgmdns runs as `nonroot`) and
  `chown -R aj:aj /home/aj/jellyfin`; images for orgmdns/orgmserver come from a separate tarball.
