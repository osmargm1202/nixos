# macbook13 (server)

## AppLogin para Admin y Automation

Admin y Automation usan los permisos de AppLogin en macbook13. Automation recibe del proxy
la identidad validada por AppLogin o la del equipo reconocido por Tailscale. La credencial
compartida vive en `~/Code/orgm-automation/data/controller/app-login-proxy-proof` y en el
include privado de Nginx `/etc/orgm-automation/nginx-app-login-proof.conf`.

El 23 de diciembre de 2026 se aplicó solo la configuración generada de Nginx con un drop-in
manual (`/usr/local/lib/systemd/system/nginx.service.d/90-orgm-app-login.conf`) que fijaba
`ExecStart` a una `nginx.conf` vieja. El 29 de diciembre de 2026, al añadir el vhost
`pihole.local`, se comprobó que la unidad generada ya incluye ambos portales y se retiró el
drop-in (copia en `/root/old-nginx-dropin/`) y la raíz de GC `orgm-app-login-nginx`. Si vuelve a
aparecer un drop-in con `ExecStart=` en esa carpeta, los cambios de Nginx del repo no se aplican.

MacBookPro14,1 (2017 13", no Touch Bar, no T2 chip). Hardware verified 2026-12-07 from the NixOS live ISO.

| | |
|---|---|
| CPU / RAM | i5-7360U 2c/4t 15 W, 7.6 GB, VT-x |
| Disk | Apple NVMe 128 GB (`nvme-APPLE_SSD_AP0128J_C089017042DHV52AX`), 14 % worn |
| GPU | Intel Iris Plus 640 only (Mesa `iris`, VA-API `iHD`); no discrete GPU |
| Net | BCM4350 Wi-Fi (`brcmfmac`, works without the Apple board file), no Ethernet |
| Bluetooth | BCM4350C0 UART: powers on and scans without the patchram; A2DP/pairing untested |
| Internal panel | 2560x1600, **faulty (goes black)** -> disabled with `video=eDP-1:d`; external monitor only |
| Battery | `A1713` / part 020-00946 (11.4 V, 54.5 Wh). Measured `charge_full` 979 mAh vs 4790 design (~20 %), 455 cycles |

## Role (2026-12-09): server for automations and administrative processes
`macbook13` is now an unattended **server** (`nixosConfigurations.macbook13`, role `terminal`,
`server.nix`); hub `orgm.or-gm.com`, login `login-macbook13.or-gm.com`. The phase A desktop is kept as
`nixosConfigurations.macbook13-desktop` (`default.nix`, `gnome.nix`). Reparto completo de equipos:
`docs/hosts-roles.md`. No LUKS on purpose; no GUI (internal panel off, external monitor not needed);
Podman rootless with linger, no Docker. Applesmc exposes no charge limit: keep the weak battery
(~20 % of design) in mind on permanent AC.

Capacity: 2c/4t and 7.6 GB RAM (+ zram). Admin (FastAPI), Postgres, MinIO and Vaultwarden are light;
the Automation containers (controller, claro, edeeste, tss with Chromium workers) are the heavy part:
run them one by one after the cutover and watch `free -h` / `btop`.

### Status 2026-12-09: CUTOVER DONE
The services run on macbook13 (`orgm.macbook13.services.enable = true`); Lenovo no longer defines them (its
copies of `/var/lib/orgm-admin`, `/var/lib/vaultwarden` and `~/Code/orgm-automation/data` are untouched backups: delete
once the owner is satisfied). What was done, for the record:
- Order used: hub `dis.or-gm.com` on Lenovo first, then Lenovo's automation containers, tunnel, admin, MinIO,
  Postgres and Vaultwarden were stopped; `pg_dumpall` (29 tables, SHA-256 checked), `/var/lib/orgm-admin/minio` and
  `/var/lib/vaultwarden` (2 users / 335 ciphers, identical) went over as a tar with checksums; automation `data/` was
  copied with `podman unshare tar` (keeps the subuid owners) and the five `:latest` images with `podman save -m | podman load`
  (IDs identical). DNS: `adm`/`automation` A records now point at 100.116.128.87; `vw`/`admin-s3` follow the tunnel.
- Running here: controller, claro, edeeste (as on Lenovo); `tss` and `backup` were not running there and are not started.
- The Mac's Wi-Fi gives ~2 MB/s: moving 7 GB of images took ~1 h. Keep that in mind for the next big transfer.
- `nix copy` to this host fails (not a trusted user): build here with `nix build` after `rsync` of the repo; private GitHub
  flake inputs must be copied first (`nix copy` of their `outPath`, content-addressed) and rooted in `~/stage/input-*`.

### Two stages, one flag (`orgm.macbook13.services.enable`)
- **standby (now):** base server, Tailscale, Codeman hub, Podman, `~/Code` with the five projects
  (code only; `orgm-automation/data` stays on Lenovo). Nothing from Lenovo's production runs here.
  The cutover closure is pre-built and pre-copied to the Mac, so the switch is quick.
- **cutover (needs the owner's explicit OK):** ORGM Admin + Postgres 17 + MinIO, Vaultwarden, the
  Cloudflare tunnel `lenovo`, Automation proxy, app-login (`login-macbook13.or-gm.com`).

### Cutover (Lenovo -> macbook13), in this order
1. **Hub names first:** deploy Lenovo with the hub at `dis.or-gm.com` (already in `lenovo/server.nix`)
   and confirm `dis.or-gm.com` answers. Only then set `orgm.macbook13.hubDns = true`
   (otherwise both hosts fight for `orgm.or-gm.com`).
2. Data, with the Lenovo services stopped (never two writers, never two tunnel connectors):
   - Postgres: `pg_dumpall` on Lenovo -> `/var/lib/orgm-admin-import/postgres.sql` on the Mac
     (the module restores it on first start; verify row counts and a SHA-256 on both sides).
   - MinIO: copy `/var/lib/orgm-admin/minio` (data + config, both buckets) keeping owners.
   - Vaultwarden: `/var/lib/vaultwarden` (db + `-wal`/`-shm` together, `rsa_key.pem`, `config.json`,
     `attachments/`, `sends/`) owned by `vaultwarden`.
   - Automation: `~/Code/orgm-automation/data` (stop the containers on Lenovo first; its AGENTS.md:
     no two executors, no repeated payments) and rsync the working tree once more.
3. Move the Cloudflare tunnel connector: stop `cloudflared-tunnel` on Lenovo, start it on the Mac
   (same token, `secrets/shared/cloudflared-lenovo.yaml`). DNS (`vw`, `admin-s3` CNAME to the tunnel,
   `adm.or-gm.com` A to the Mac's Tailscale IP) changes only at this step.
4. Set `orgm.macbook13.services.enable = true` (and `hubDns = true`), commit, deploy with
   `sudo nixos-rebuild switch --flake path:/home/osmarg/Hobby/nixos#macbook13`.
5. Lenovo: remove `orgm.adminHost.enable`, `orgm.vaultwarden.enable`, `orgm-automation.nix` and the
   tunnel from `lenovo/server.nix`; update `lenovo/PENDING.md`.
6. `orgm-nextcloud` (Arch + i3 container with the sync client): developed and tested on Lenovo first,
   deployed here after its own acceptance tests (`~/Code/orgm-nextcloud/readme.md`). PostgreSQL dumps
   go to `server.or-gm.com:/home/osmarg/backups/orgm-admin/macbook13/postgresql/` (SHA-256 verified).

## GPU / display policy
Compositors render on the Iris GPU (`hardware.graphics`, `intel-media-driver`, `LIBVA_DRIVER_NAME=iHD`).
Verify after install: `eglinfo -B | grep -i renderer` must say Mesa Intel, not `llvmpipe`.
Set `orgm.macbook13.internalDisplay = true` after the screen is replaced (also re-enables lid handling).

## Install (erases macOS completely)
The machine is booted from the NixOS installer USB (root password set by the owner, not stored here).
1. `git add -N nixos/hosts/macbook13` and `nix build .#nixosConfigurations.macbook13.config.system.build.toplevel`.
2. From the PC (same LAN), without rebooting yet:
   ```sh
   SSHPASS=... nix run github:nix-community/nixos-anywhere -- --flake .#macbook13 \
     --target-host root@<ip> --env-password --no-reboot
   ```
3. Set the account password privately: `ssh root@<ip> nixos-enter --root /mnt -c 'passwd osmarg'`, then reboot and remove the USB.
4. Connect an external monitor *before* booting (internal panel is off). `sudo tailscale up` to join as `macbook13`.
5. Wi-Fi: NetworkManager (join once; the installer's connection is not carried over).

## Hardware notes (verified on the machine)
- **Shared config:** the host sets `orgm.personalDesktop.enable = true`, so it gets the
  same desktop policy as x13/envy/osmar. Only peripherals live in this directory.
- **Audio:** Cirrus CS8409 needs the out-of-tree `snd-hda-codec-cs8409`
  (`nixos/hardware/snd-hda-macbookpro.nix`, built from the running kernel's `sound/hda`).
  It loads from `updates/`; PipeWire then exposes `Built-in Audio Analog Stereo`.
- **Sleep does not work:** deep S3 and `s2idle` (with and without `nvme.noacpi=1`,
  `nvme_core.default_ps_max_latency_us=0`) never resume and btrfs reports I/O errors on
  screen; the disk itself is healthy (scrub clean). `systemd.sleep.settings.Sleep`
  therefore refuses suspend/hibernate. Do not run `systemctl suspend` on this host.
- **Boot logo:** Apple firmware has no BGRT image; `nixos/packages/plymouth-apple.nix`
  supplies an Apple fallback for the `bgrt` theme.
- **Tailscale:** joins with `tailscale_key` from `secrets/shared/tailscale.yaml`
  (reusable, 90 days; rotate it before it expires).
- **Touchpad gestures:** Hyprland/Sway dotfiles define 3-finger swipes (see
  `dotfiles/config/profiles/*`). Dotfiles are seeded once per machine; existing
  machines pick up changes through `orgm-dot`.
