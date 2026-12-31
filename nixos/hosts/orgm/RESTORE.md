# osmar: reinstall on btrfs and restore (runbook for the x13 session)

Written 2026-12-31. This is a local continuity note, not authorization: verify the runtime
state first and get an explicit OK from the owner before the destructive phases. Never put
passwords, keys or decrypted secrets in this file.

## Goal
Format osmar's NVMe (`nvme-WD_BLACK_SN770_1TB_22121P800756`, 931 GB, today ext4: ESP, root 100 G,
swap, home 823 G) as GPT + ESP 2 G + one btrfs with subvolumes `@ @home @nix @log @swap`
(`nixos/hosts/orgm/disk.nix`), install the `osmar-btrfs` configuration with `nixos-anywhere`
run **from x13**, then put the backed-up files back. Nothing in `disk.nix` touches the HDD.

## Layout of the cold-storage HDD (`~/Archivo`, btrfs label `archivo`, UUID `61bbb736-3928-4393-bb13-3ad7462a7409`)
It will be the only copy of the data below, so it must never be formatted, mounted from disko, or
touched by the installer. Check `lsblk -o NAME,SIZE,SERIAL` (serial `WD-WCC2EHV64626`, 500 GB, SATA) before
and after kexec: kernel names change.

| On the HDD | Restore to |
|---|---|
| `steam/steamapps/{common/<dota 2 beta, Hollow Knight Silksong>, appmanifest_570.acf, appmanifest_1030300.acf}` | `~/.local/share/Steam/steamapps/` |
| `Games/` | `~/Games/` |
| `Apps/windows/` (Windows VM disk, 58 GB sparse) | `~/Apps/windows/`: `chattr +C` the empty target dir first (btrfs CoW fragments VM images), then `rsync -aHAXS` |
| `Nextcloud/` (+ `config/Nextcloud/`) | `~/Nextcloud/`, `~/.config/Nextcloud/` (close the client first; the sync journal `.sync_*.db` is copied separately) |
| credentials, sessions, repos (see "Still to back up") | same relative paths under `~` |

These large dirs may instead stay on the HDD and be used in place (`~/Archivo` is mounted in the new config too).

## Prerequisites (check each one; do not assume)
1. Backup complete and verified (`rsync -rn --itemize-changes` clean) and the owner said "formatea".
2. **Wired network.** osmar is on Wi-Fi (`wlo1`) today; the kexec installer has no Wi-Fi. Plug a cable into
   `enp4s0` (it showed NO-CARRIER on 2026-12-31) and note the IP it gets. Tailscale does not survive kexec: use the LAN IP.
   If there is no cable, boot a NixOS minimal USB instead and run only the `disko,install` phases.
3. x13's key `osmarg@x13` already enters osmar (`ssh osmarg@osmar` over Tailscale, tested 2026-12-31) and is declared
   for the new system in `configurations.nix` (`osmar-btrfs`). kexec needs root: use `--ssh-option` with a root-capable
   user. nixos-anywhere needs passwordless sudo for a non-root user: ask the owner for the sudo password once, add a temporary
   `/etc/sudoers.d/zz-reinstall` (`osmarg ALL=(ALL) NOPASSWD:ALL`) on osmar over SSH, and never store the password. The disk is
   wiped by the install, so the file disappears with it.
   Gate file: do not start any destructive phase until `~/Archivo/respaldo-2026-12-31/LISTO` exists on osmar (written by the
   osmar session after the backup was verified) and the owner has said "formatea" with the cable plugged in.
4. `claude auth login` is valid on x13 and `~/Hobby/nixos` there equals `origin/main` after this work is pushed.
   The private flake input `dota-stats` cannot be fetched as root: build as the user (`nix build` first), then
   hand the closure to nixos-anywhere (`--build-on local`).
5. RAM: osmar has 31 GB, enough for kexec.

## Final resync (right before kexec, with the owner's apps closed)
The backup in `~/Archivo/respaldo-2026-12-31/` (home 50 GB, root 8 MB, config-old 5 GB) was verified on 2026-12-31 16:15; only live files differed
(`.claude`, Steam `config`, webapps, `.var/app`, syncthing, tailscale). Re-run `sudo bash ~/Archivo/respaldo-2026-12-31/resync-final.sh` on osmar
(incremental, a few minutes; the log is root-only: `.respaldo.log`) after closing the browser, Steam, Syncthing and every agent except yours, then
re-run the dry-run comparison. The Nextcloud copy (`~/Archivo/Nextcloud`, journal included) was verified identical with the client closed;
keep that client closed. Originals are NOT deleted by hand: the format wipes them.

## Dry checks (safe, no disk touched)
```sh
nix build .#nixosConfigurations.osmar-btrfs.config.system.build.toplevel --no-link   # already built 2026-12-31
nix build .#nixosConfigurations.osmar-btrfs.config.system.build.diskoScript --no-link
nix run github:nix-community/nixos-anywhere -- --flake .#osmar-btrfs --vm-test        # layout in a VM
```

## Install (from x13), in phases so the password and keys can be placed before reboot
```sh
nix run github:nix-community/nixos-anywhere -- --flake .#osmar-btrfs \
  --target-host osmarg@<LAN-IP> --build-on local \
  --ssh-option StrictHostKeyChecking=no --ssh-option UserKnownHostsFile=/dev/null \
  --phases kexec,disko,install --no-reboot
```
Then, still inside the installer (`ssh root@<LAN-IP>`), before rebooting:
1. Mount the HDD **read-only** if it is needed during the restore: `mount -o ro /dev/disk/by-uuid/61bbb736-3928-4393-bb13-3ad7462a7409 /mnt/hdd`.
2. Set the user's password (the declared user has none): `nixos-enter --root /mnt -c 'passwd osmarg'` (owner types it).
3. Restore the age key first so system sops can decrypt on first boot:
   osmarg is uid 1000, gid 1000 (not 100), and the parent directories must be theirs too or Home Manager cannot write:
   `install -d -m700 -o 1000 -g 1000 /mnt/home/osmarg/.config{,/sops,/sops/age}` and then
   `install -m600 -o 1000 -g 1000 /mnt/hdd/respaldo-2026-12-31/home/age-keys.txt /mnt/home/osmarg/.config/sops/age/keys.txt`.
   (The original `keys.txt` is a symlink into `~/Nextcloud/Documentos/keys/age.txt`; `age-keys.txt` is a real, byte-identical copy, so it works before Nextcloud is synced.)
   Also restore `/etc/ssh/ssh_host_*`, `/var/lib/tailscale`, `/var/lib/bluetooth`, `/etc/NetworkManager/system-connections`
   into `/mnt` with the original owners and modes (the old host keys keep `known_hosts` valid everywhere).
4. Reboot (`--phases reboot` or `reboot`) and `ssh osmarg@osmar` over Tailscale.

## After first boot (in this order)
1. `systemctl --failed`, `systemctl --user --failed`. The ACME unit `acme-order-renew-sun.or-gm.com` was already failing
   on 2026-12-31 with a missing `/run/secrets/CLOUDFLARE_DNS_API_TOKEN`; it is expected until system sops can read the age key.
2. Restore `~/.ssh`, `~/.gnupg`, keyrings, tokens (`~/.claude`, `~/.codex`, `~/.pi`, `~/.omp`, `~/.agentmemory/.env`), browser profiles,
   Steam `config`/`userdata`/`compatdata`, then the big data from the table above, with owner `osmarg`.
3. Clone repos (`~/Hobby/nixos`, etc.) and push or restore the ones that had unpushed work.
4. Compare the clean `~/.config` with the pre-reinstall copy saved on the HDD (`config-old/`): that diff is what the
   automatic system does not create by itself (the owner asked for this).
5. Make the new layout the default: point `osmar` at `hardware-configuration-btrfs.nix` + `disk.nix`
   (or keep the alias `osmar-btrfs`), then `nh os switch . -H osmar-btrfs` and reboot twice.
6. `agent-memory-setup --check`, `agent-memory-flush`, and save a note in agentmemory with the final state.

## Still to back up before running this (status 2026-12-31)
Done: Dota 2, Hollow Knight Silksong, `~/Games`, Windows VM image (verified). In progress: `~/Nextcloud`.
Missing: `~/.ssh`, `~/.gnupg`, `~/.config/sops/age/keys.txt`, keyrings, syncthing identity, agent tokens and histories,
browser/webapp/VS Code profiles, Steam `config`/`userdata`/`compatdata`, root state (`/etc/ssh/ssh_host_*`, tailscale, bluetooth, NetworkManager),
`~/Documents`, `~/Pictures`, a full copy of `~/.config` for comparison, and repos with unpushed work (kerimet, orgm-multimedia,
Code/calc*, hvac-ep200 which has no remote, Server/mac/orgm-automation, Server/slci/slc-manage).
The HDD had about 80 GB free after Nextcloud on 2026-12-31; its SMART was PASSED (0 reallocated, 60 038 power-on hours).
Owner decision: no second copy elsewhere; the HDD is the single copy.
Owner decision (2026-12-31): no LUKS on osmar (games and processing desktop); LUKS is for envy, x13 and laptops.
