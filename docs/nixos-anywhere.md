# Installing NixOS on another server with nixos-anywhere

Playbook distilled from the `orgm-server` install (Arch -> NixOS, 2026-12-03).
Host-specific details: `nixos/hosts/orgm-server/README.md`.

## 1. Before touching the machine
- Inventory the target: `lsblk -o NAME,SIZE,MODEL,SERIAL,UUID,MOUNTPOINT`, `ls -l /dev/disk/by-id`,
  UEFI or BIOS, NIC name, IP/gateway, RAM (kexec needs about 2 GB), running services, where data lives.
  Kernel names (`sda`/`sdb`) swap between boots: use by-id / UUID / partlabel everywhere.
- Back up everything that lives on the disk to be formatted and verify it (checksums, a test restore).
  Data that must survive goes on a different disk. Get explicit user OK before formatting.
- Only the system disk goes in `disko`. A data disk is mounted from `default.nix` by UUID with
  `nofail` (not from `hardware-configuration.nix`, which nixos-anywhere regenerates), so an install cannot format it.
- Add the host to `configurations.nix` (role `terminal`), write `nixos/hosts/<host>/{default,disk}.nix`.
  Put the installing user's SSH public key in `users.users.<u>.openssh.authorizedKeys.keys`:
  without it you are locked out after the reboot.
- `git add -N` new files (flakes only see tracked or intent-to-add files). Private flake inputs need a git credential.
- Validate first: `nix build .#nixosConfigurations.<host>.config.system.build.toplevel` and
  `nixos-anywhere ... --vm-test` (checks the disko layout in a VM without touching a disk).

## 2. Pick a network path that survives kexec
The kexec installer has no Tailscale and no local config. Use the public IP/DNS name (forwarded SSH) or the
LAN, never a Tailscale address. Two networks can both be 10.0.0.0/24: check the gateway MAC before trusting a private IP.
A non-root user with passwordless sudo is enough; root login is not needed.

## 3. What must be injected with `--extra-files` (mode 700, delete afterwards)
- `var/lib/sops-nix/key.txt`: the age identity. System sops decrypts during activation, before `/home`
  is mounted, so it must live on the system disk. The Home Manager key is separate (`~/.config/sops/age/keys.txt`).
- `var/lib/tailscale/`: keeps the node identity and IP.
- Samba `*.tdb`, anything else with identity. SSH host keys: `--copy-host-keys`.

## 4. Command
```sh
nix run github:nix-community/nixos-anywhere -- \
  --flake .#<host> --target-host <user>@<public-name> -i ~/.ssh/id_rsa \
  --ssh-option StrictHostKeyChecking=no --ssh-option UserKnownHostsFile=/dev/null \
  --copy-host-keys --extra-files ./extra-files \
  --generate-hardware-config nixos-generate-config nixos/hosts/<host>/hardware-configuration.nix
```
Wait for the reboot, then `ssh` in. A VPS (e.g. Contabo) can be reinstalled from the provider panel if it fails.

## 5. After the install (in this order)
1. If `/home` is reused from the old OS, its stale state breaks login (prompt but no typing, `bleopt` errors).
   `orgm-dot pull bash` (backs up first), move aside `~/.local/share/blesh` and `~/.cache/blesh`,
   move aside files Home Manager refuses to overwrite, and turn stow symlinks into real copies.
2. The checkout the dotfile bootstrap reads (`~/Hobby/nixos`) must be current.
3. Local-only container images: `docker load`. Images from a registry: pull them (`docker load` drops digests,
   so digest-pinned refs fail). Images that vanished upstream (e.g. `minio/minio`): build with `dockerTools`.
4. Fix ownership of service dirs (registry data, `services/`), otherwise tmpfiles/registry fail.
5. Cloudflare tunnels are remote-managed: change the ingress through the API, then DNS. Keep a snapshot to revert.
6. Switch bootstrap flags off, then reboot twice: `systemctl --failed`, `systemctl --user --failed`, container health, data counts.
7. Delete `extra-files`, temporary sudoers and helper scripts; rotate any secret that was printed.

## 6. Recurring gotchas
- systemd-resolved stub on :53 clashes with Pi-hole/DNS servers: `DNSStubListener = "no"`.
- Services that create their own home (`docker-registry` `createHome`) reset permissions: set it to false.
- tmpfiles refuses unsafe ownership transitions (root dir under a user-owned parent).
- A oneshot setup unit that exits 1 on a second boot: `SuccessExitStatus = [ 1 ]`.
- Public TLS: ACME DNS-01 with a Cloudflare token; the nginx 443 vhosts the old server had must exist before formatting.
- Never print tokens: mask before logging (a bad sed mask leaked a tunnel token once).
- Notify the owner with `~/.local/bin/agent-push question|done "..."`.
- Before every `nixos-rebuild` on a server, make sure its checkout equals the repo (`git pull`, or
  `rsync -rnci` dry run). Switching from a stale copy silently reverts earlier fixes and restarts the stacks.
- nginx `recommendedProxySettings` re-adds `Host` after a custom `proxy_set_header Host`; MinIO answers
  400 to duplicate Host headers (images stop loading). Use `recommendedProxySettings = false` there.

## 7. Lessons from `fifrex` (BIOS laptop, 2026-12-16)
- Check `[ -d /sys/firmware/efi ]` first. Legacy BIOS: use an **MBR (msdos) table** with the root
  partition active and `boot.loader.grub.device` set (disko `type = "table"; format = "msdos"`).
  GPT + EF02 installed fine but the HP EliteBook 8570p answered "Boot Device Not Found" (no active
  protective-MBR entry); a GPT+ESP layout does not boot in legacy mode at all. Match the BIOS mode
  of the machine to the layout *before* formatting.
- One btrfs with a subvolume per mount (`@`, `@home`, `@nix`, `@log`, `@swap`) is declared in disko
  (`swap.swapfile.size`); reusing the old `/home` means restoring it from a backup first.
- Back up to the external data disk with `tar` (NTFS drops owners/permissions); `docker save` the
  images that vanished upstream (`minio/minio`).
- Tailscale-only SSH: keep `/var/lib/tailscale` in `--extra-files` and test `ssh` over the tailnet
  before closing the old path. Docker published ports bypass the host firewall: bind `127.0.0.1`.
  Match LAN rules by source address (`-s 10.0.0.0/24`), not by interface, when the router forwards ports.
- A different user owning the data (`aj`, uid 1001 here) needs `owner` on `orgm.stacks` and a chown
  of the restored home (uid 1000 → 1001).
- External USB/NTFS disks: `orgm.storageRecovery` (see `nixos/hosts/fifrex/storage-recovery.nix`).
- No USB stick? Netboot the installer: build `kernel + initrd` of `netboot-minimal` and an iPXE with the
  boot script **embedded** (`pkgs.ipxe.override { embedScript = ...; }`), serve them from a Windows PC
  with Tiny PXE Server in ProxyDHCP mode (no router change). Lessons: the iPXE bundled with Tiny PXE is
  old (no relative URLs, HTTP root surprises): put `bzImage`/`initrd` on **TFTP** with absolute
  `tftp://<ip>/` URLs in the embedded script and set the legacy file name (`.kpxe`) as the boot file.
  The firmware mode must match the iPXE binary (`.kpxe` legacy, `.efi` UEFI).
  Run `nixos-anywhere --phases disko,install` and reboot yourself once the firmware mode is right.
- Tailscale restored from old state may keep `RouteAll`: a peer advertising `172.18.0.0/24` hijacked the
  Docker bridge and published ports (MinIO) stopped answering. Use `--accept-routes=false` on servers
  (`ip route get <container-ip>` shows `tailscale0` when this happens).
- Restored `/home` keeps root-owned service dirs (Jellyfin config) and container users (`nonroot` uid
  65532 for orgmdns): chown them after the uid remap, or the service crash-loops.
- Test the storage watchdog with a real unbind/bind of the USB device
  (`echo 1-2 > /sys/bus/usb/drivers/usb/{unbind,bind}`): systemd stops units that `Require` the mount
  *before* the watchdog runs, so they are `inactive`, not `failed`; the watchdog must remember those too.
  NixOS unit names differ from Arch (`samba-smbd.service`, not `smb.service`).
