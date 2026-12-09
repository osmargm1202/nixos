# hpelite

**Status (2026-12-09): shelved.** The tablet keeps Windows 11 Pro (reset to a clean install by the owner) and
will run Zenon, reachable over Tailscale by the agent that configures it. This host and the installer are kept
for a future Linux install; nothing here is deployed. Linux was never installed: the Wi-Fi problem in the stock
installer was not diagnosed.

## How the installer ISO was built (2026-12-09)
`nixos/hosts/hpelite/installer.nix` is the minimal 26.11 ISO plus NetworkManager, redistributable firmware,
usbmuxd, SSH (owner's key for root and `nixos`) and diagnostic tools. It is exposed as the flake output
`nixosConfigurations.hpelite-installer` (see `flake.nix`).
```sh
nix build .#nixosConfigurations.hpelite-installer.config.system.build.isoImage -o hpelite-iso
ls hpelite-iso/iso/*.iso      # nixos-minimal-26.11.<date>-x86_64-linux.iso, about 1.5 GB
sudo dd if=hpelite-iso/iso/*.iso of=/dev/sdX bs=4M status=progress oflag=sync
```
Takes a few minutes (mostly squashfs); everything else is cached. The last copy is `~/hpelite-installer.iso` on osmar.

HP Elite x2 1012 G2 (detachable 12" tablet). Hardware read from the Windows `dxdiag` on 2026-12-09.

| | |
|---|---|
| CPU / RAM | Core i7-7600U (2c/4t), 16 GB |
| GPU | Intel HD Graphics 620 (Mesa `iris`, VA-API `iHD`), panel 2736x1824 at 200 % |
| Wi-Fi / BT | Intel Wireless-AC 8265 (`iwlwifi`, firmware in linux-firmware). **No Ethernet port.** |
| Audio | Conexant ISST codec (works with the stock kernel / SOF) |
| Firmware | HP BIOS P87 01.51 (UEFI), Windows 11 Pro 23H2 (build 22631) preinstalled |
| Disk | NVMe (model not in dxdiag: confirm with `lsblk` before formatting) |

## Install (erases Windows 11)
The tablet has no Ethernet, so the installer must bring its own network path.
1. Build the USB image on the PC: `nix build .#nixosConfigurations.hpelite-installer.config.system.build.isoImage`
   and write it with `sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress oflag=sync`.
   It is the minimal ISO plus NetworkManager (`nmtui`), all redistributable firmware, SSH with the owner's key,
   and `usbmuxd` (iPhone tethering).
2. BIOS: press **F10** at the HP logo, disable Secure Boot (or enroll it later), boot the USB with **F9** / Esc.
   Check that Secure Boot is still off after saving (some HP firmware turns it back on).
3. Network, in this order of preference:
   - `nmtui` -> Wi-Fi (Intel 8265). If no `wlan0`: `ip link`, `rfkill list`, `dmesg | grep -i iwlwifi`, `lspci -nn | grep -i net`.
   - USB hub with a USB Ethernet adapter (r8152/ax88179 are in-kernel).
   - Phone USB tethering (Android: RNDIS/CDC; iPhone: usbmuxd).
4. Note the IP (`ip -4 a`) and install from the PC, like macbook13:
   ```sh
   git add -N nixos/hosts/hpelite
   nix run github:nix-community/nixos-anywhere -- --flake .#hpelite \
     --target-host root@<ip> --no-reboot \
     --generate-hardware-config nixos-generate-config nixos/hosts/hpelite/hardware-configuration.nix
   ```
   Confirm the disk first (`ssh root@<ip> lsblk -o NAME,SIZE,MODEL,SERIAL`) and set `device` in `disk.nix`
   to its `/dev/disk/by-id/...` path.
5. `ssh root@<ip> nixos-enter --root /mnt -c 'passwd osmarg'`, reboot, remove the USB, `sudo tailscale up` (hostname `hpelite`).

## Tablet notes
- `i915.enable_psr=0`: Panel Self Refresh gives a black screen after resume on the 1012 G2 (reported on Manjaro).
- `hardware.sensor.iio` provides auto-rotation (accelerometer); touch and the Wacom-style pen work in-kernel.
- Reported not to work on Linux: Fn brightness / mic-mute keys (reported as `KEY_FN_ESC`; brightness itself works).
- Not verified here: fingerprint/IR camera (Intel AVStream), sleep, rotation.

## Alternative: keep Windows 11 Pro for Zenon
The dxdiag shows **Windows 11 Pro**: Remote Desktop host, Hyper-V, BitLocker, group policy and auto-logon are available,
so this unit can run Zenon natively (no VM, no GPU passthrough, battery acts as a short UPS). It is not an obstacle.
Lenovo's Windows VM stays as is until a Zenon install on this tablet is proven.
