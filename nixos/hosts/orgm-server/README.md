# orgm-server

Replaces the Arch Linux home server (Tailscale node `orgm`, 100.100.134.21,
HP EliteDesk 800 G3). Flake output: `nixosConfigurations.orgm-server`
(role `terminal`: same Bash/ble.sh/history, tmux, Syncthing and Claude Code /
Codex / Pi setup as the other hosts, plus the server pieces below).
Installed remotely with nixos-anywhere + disko on 2026-12-03.

Context and decisions: auto-memory `orgm-server-migration`; earlier inventory in
`~/Server/orgm/nixos-server` (Syncthing folder shared with the server).

## Layout

- `disk.nix` — disko layout for the **system SSD only** (by-id path). The 3 TB
  data disk (ext4, UUID `f163729b-15c2-4199-9749-6bdfe503afc8`) is not declared in
  disko, so an install cannot format it. It is mounted at `/home` from
  `default.nix` (not from `hardware-configuration.nix`, which nixos-anywhere
  regenerates) with `nofail`. Kernel names swap between boots (`sda`/`sdb`):
  always use by-id / UUID / partlabel.
- `services.nix` — native services: Jellyfin 10.11.11 (same layout as the
  container, bind mounts `/media/peliculas|series`), Pi-hole FTL 6.7.1 (fully
  declarative: upstreams, local records, StevenBlack list; the web password hash
  comes from sops), OCI registry (`~/docker-registry`), Samba (Code, Jellyfin,
  server), nginx (host-name → port map; public TLS for `orgmcr.or-gm.com`
  and `drone.or-gm.com`, tailnet-only `sync.or-gm.com`, ACME by DNS-01 through
  the Cloudflare token in `secrets/shared/cloudflare.yaml`).
- `stacks.nix` — Compose stacks without a native module, plus the MinIO image
  for Dagendang built by Nix (`minio/minio` is no longer published).
- `default.nix` — Docker, fail2ban, firewall (LAN rules on `eno1`), Tailscale
  identity, Cloudflare Tunnel connector (token in
  `secrets/shared/cloudflared-orgm-server.yaml`), `/home` mount.
- `orgm.server.bootstrap = true` keeps services that own state on `/home`
  from starting until a restore is finished (set to `false` for normal operation).

## Not native on purpose

- **Immich**: nixpkgs 26.05 marks 2.7.5 insecure (CVE-2026-59258, CVE-2026-82272,
  no more 2.x updates). It runs as pinned official containers on the existing
  library and PostgreSQL data **in place** (no copy; there is no spare space).
- **ROMM, WebODM, Dagendang, msg-orgm, analisis-edes, orgm-lp, orgmdns,
  orgmserver**: no module; Docker Compose stacks (`server/stacks/*.yaml`, images
  pinned by digest, env files in `/home/osmarg/services/<name>/`, outside Git).
- **MinIO (Dagendang assets)**: nixpkgs flags it insecure. Accepted with the
  server bound to loopback and the public route (`s3.dagendang.com`) going
  through an nginx front that only allows GET/HEAD.

## Remote install (what actually worked)

The server and the admin PC are on different networks that both use
`10.0.0.0/24`, and Tailscale is not available inside the kexec installer. Use a
path that survives the kexec: the public name (`server.or-gm.com:22`, forwarded
by the router).

```sh
nix run github:nix-community/nixos-anywhere -- \
  --flake .#orgm-server \
  --target-host osmarg@server.or-gm.com -i ~/.ssh/id_rsa \
  --ssh-option StrictHostKeyChecking=no --ssh-option UserKnownHostsFile=/dev/null \
  --copy-host-keys \
  --extra-files ./extra-files \
  --generate-hardware-config nixos-generate-config nixos/hosts/orgm-server/hardware-configuration.nix
```

`osmarg` with passwordless sudo is enough (no root login needed). `--vm-test`
validates the disko layout without touching a disk. `extra-files/` (mode 700,
delete it afterwards) holds `var/lib/tailscale/` (keeps the node and IP),
`var/lib/samba/**/*.tdb` (user database) and `var/lib/sops-nix/key.txt` (the shared
age identity: system sops decrypts during activation, **before** `/home` is
mounted, so the key must live on the SSD).

## After the install

1. Home Manager may refuse to link over old stow symlinks in `/home`: move file
   conflicts aside and replace directory symlinks by real copies.
2. The repo checkout the dotfile bootstrap reads is `~/Hobby/nixos`; it must be
   current (`dotfiles/apps`).
3. `docker load` for local-only images (`orgmdns`, `orgmserver`, Strapi); images
   from `orgmcr.or-gm.com` are pulled from the local registry (`networking.hosts`
   maps the name to 127.0.0.1). `docker load` does not keep digests.
4. `/home/osmarg/docker-registry/data` must belong to `osmarg` (the registry runs
   as that user); `/home/osmarg/services` too, or tmpfiles refuses to create the
   stack directories.
5. Cloudflare: PUT the tunnel configuration (ingress → `127.0.0.1:<port>`).
   Services moved to Lenovo (vw, admin) are not routed here.
6. `bootstrap = false` and switch.
7. Shell state carried over from the old OS breaks login (prompt shows, keys are
   ignored, `bleopt` errors, `Bad file descriptor`). `orgm-dot bootstrap` keeps
   existing files, so run `orgm-dot pull bash` (backs up first) and move aside
   `~/.local/share/blesh` (old ble.sh copy, double-sourced with the NixOS one) and
   `~/.cache/blesh` (stale keymap cache from another build). Also check
   `systemctl --user --failed` for leftover units from the old install.
