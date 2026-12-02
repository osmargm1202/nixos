# orgm-server

Replaces the Arch Linux home server (Tailscale node `orgm`, 100.100.134.21,
HP EliteDesk 800 G3). Flake output: `nixosConfigurations.orgm-server`
(role `terminal`: same Bash/ble.sh/history, tmux, Syncthing and Claude Code /
Codex / Pi setup as the other hosts, plus the server pieces below).

Context and decisions: auto-memory `orgm-server-migration`; earlier inventory in
`~/Server/orgm/nixos-server` (Syncthing folder shared with the server).

## Layout

- `disk.nix` — disko layout for the **system SSD only** (by-id path). The 3 TB
  data disk (`sdb`, ext4, UUID `f163729b-15c2-4199-9749-6bdfe503afc8`) is not
  declared, so a remote install cannot format it. It is mounted at `/home` in
  `hardware-configuration.nix` with `nofail`.
- `services.nix` — native services: Jellyfin 10.11.11 (same layout as the
  container, bind mounts `/media/peliculas|series`), Pi-hole FTL 6.7.1, OCI
  registry (`~/docker-registry`), Samba (Code, Jellyfin, server), nginx
  (host-name → port map used by Cloudflare Tunnel; replaces Nginx Proxy Manager).
- `stacks.nix` — Compose stacks without a native module (see below).
- `orgm.server.bootstrap = true` keeps services that own state on `/home`
  from starting until the restore is finished.

## Not native on purpose

- **Immich**: nixpkgs 26.05 marks 2.7.5 insecure (CVE-2026-59258, CVE-2026-82272,
  no more 2.x updates). It runs as pinned official containers on the existing
  library and PostgreSQL data **in place** (no copy; there is no spare space).
- **ROMM, WebODM, Dagendang, msg-orgm, analisis-edes, orgm-lp, orgmdns,
  orgmserver**: no module; Docker Compose stacks.

## Remote install (no trip to the server)

Prerequisites: SSH key access as root (or temporary passwordless sudo) on the
Arch host, verified backups on `sdb`, and the cutover checklist below.
Check `nix run github:nix-community/nixos-anywhere -- --help` first; the flags
below are the intended shape:

```sh
nix run github:nix-community/nixos-anywhere -- \
  --flake .#orgm-server \
  --generate-hardware-config nixos-generate-config nixos/hosts/orgm-server/hardware-configuration.nix \
  --extra-files ./extra-files   # /var/lib/tailscale, ssh host keys, optional secrets
  root@10.0.0.20
```

Never run it without reading the disko plan: only `ata-SSD_256GB_YS20240305158709`
may be listed. After install the machine reboots into NixOS; if it does not come
back on the network, a console is needed (the Arch install is gone by then).

## Cutover checklist (summary)

1. Services moved to Lenovo (admin-backend, Vaultwarden) verified there first.
2. Save to `sdb` everything that lives on `sda`: Docker volumes of retained stacks
   (webodm, ROMM `/romm`, Dagendang), images of the custom stacks (`docker save`;
   the registry that serves them lives on this host), `/etc` (samba, nginx,
   fail2ban), `/var/lib/tailscale`, SSH host keys.
3. Install, then restore with `orgm.server.bootstrap = true`.
4. `bootstrap = false`, switch, health-check each service, reboot test.
5. Cloudflare Tunnel routes after the API token is available.
