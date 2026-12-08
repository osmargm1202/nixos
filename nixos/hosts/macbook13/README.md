# macbook13

MacBookPro14,1 (2017 13", no Touch Bar, no T2 chip). Hardware verified 2026-12-07 from the NixOS live ISO.

| | |
|---|---|
| CPU / RAM | i5-7360U 2c/4t 15 W, 7.6 GB, VT-x |
| Disk | Apple NVMe 128 GB (`nvme-APPLE_SSD_AP0128J_C089017042DHV52AX`), 14 % worn |
| GPU | Intel Iris Plus 640 only (Mesa `iris`, VA-API `iHD`); no discrete GPU |
| Net | BCM4350 Wi-Fi (`brcmfmac`, works without the Apple board file), no Ethernet |
| Bluetooth | BCM4350C0 UART: powers on and scans without the patchram; A2DP/pairing untested |
| Internal panel | 2560x1600, **faulty (goes black)**. Not part of the desktop: isolated clock screen (see below); `video=eDP-1:d` only if `orgm.macbook13.clockScreen = false` |
| Battery | `A1713` / part 020-00946 (11.4 V, 54.5 Wh). Measured `charge_full` 979 mAh vs 4790 design (~20 %), 455 cycles |

## Phases
- **A (now)**: desktop test with the shared osmarg profile (GNOME + Hyprland + light i3), same as x13/envy/osmar.
  Only deviations: no fingerprint, no Steam/emulators, `../x13/webapps.nix`, `../x13/native-desktop.nix`, `../x13/bitwarden.nix` reused.
- **B (later, user decides)**: unattended server with the light orgm services (orgm-admin, Postgres, MinIO, Vaultwarden,
  cloudflared, nginx) that Lenovo runs today; Lenovo keeps the SLCI Zenon Windows VM (GPU passthrough needs its T500).
  No LUKS on purpose. Add a `specialisation.server` (see `../x13/server.nix`) or a separate server entry then.
  Applesmc exposes no charge limit: keep the new battery out of a permanent-AC server if possible.
  **Phase B display**: with no desktop, run a `cage` kiosk (`pkgs.cage`, 0.3.0 in nixpkgs) on tty1 with
  `kitty -e peaclock` so the damaged panel keeps showing the clock. A second compositor cannot share the
  single Iris GPU with a desktop (one DRM master per GPU), which is why this only fits the headless server.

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

## Isolated clock screen (Phase A)
The internal panel shows `peaclock` full screen without being part of the desktop, in Hyprland, Sway and i3
(`orgm.macbook13.clockScreen`, default true). Everything lives in `dotfiles/config/hosts/macbook13`:
- The panel (`eDP-1`) sits 20000 px from the external monitor, so the pointer cannot cross; Hyprland
  (`lua/monitors/macbook13.lua`), Sway (`outputs.conf`) and i3 (`i3-monitor-profile` reads `~/.config/orgm/clock-screen`).
- Its workspace is named `clock`: not 1-10, not the scratchpad, never focused (`no_focus`), and navigation uses
  per-output moves (`r-1`/`r+1` in Hyprland, `*_on_output` in Sway and i3).
- Hyprland loads `lua/host.lua` (generic optional hook in `hyprland.lua`); Sway includes `host.conf`; i3 reads `config.d/90-clock-screen.conf`.
- Waybar/dock stay on the external monitor via `orgm-hypr/display-targets.json`.
Dotfiles are seeded once: on an existing install run `orgm-dot --profile <p> pull <app>` or copy these files.
