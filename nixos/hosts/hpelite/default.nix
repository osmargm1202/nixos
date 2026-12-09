# hpelite: HP Elite x2 1012 G2 (detachable tablet, i7-7600U, 16 GB, Intel HD 620,
# Intel Wireless-AC 8265, no Ethernet). Desktop with the shared osmarg profile.
# See README.md for the install path (Wi-Fi is the only network).
{ config, lib, pkgs, inputs, userName, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disk.nix
    ../../profiles/multi-desktop.nix
    ../../profiles/hyprland/hyprland.nix
    ../../profiles/i3/light-session.nix
    ../x13/webapps.nix
    ../../hardware/gpu/intel.nix
    ../../apps/deskflow.nix
    ../../apps/tailscale-authkey.nix
  ];

  orgm.i3LightSession.enable = true;
  orgm.personalDesktop.enable = true;

  # Stock kernel: iwlwifi (8265), Intel i915, the Wacom/Surface-style HID touch and
  # pen stack are all in-tree and cached.
  boot.kernelPackages = lib.mkForce pkgs.linuxPackages;
  # Panel Self Refresh leaves a black screen after resume on this model (reported
  # for the 1012 G2 with Linux).
  boot.kernelParams = [ "i915.enable_psr=0" ];

  # iwlwifi needs its ucode from linux-firmware.
  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  networking.networkmanager.enable = lib.mkDefault true;

  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
  environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

  # Tablet: auto-rotation from the accelerometer, 2736x1824 panel at 200 %.
  hardware.sensor.iio.enable = true;
  services.thermald.enable = true;
  zramSwap.enable = true;

  services.gnome.gnome-online-accounts.enable = true;
  xdg.mime.defaultApplications."inode/directory" = lib.mkOverride 40 [ "org.gnome.Nautilus.desktop" ];

  orgm.tailscale.authKey.enable = true;
  services.tailscale.extraSetFlags = [ "--hostname=hpelite" ];
  services.tailscale.extraUpFlags = [ "--hostname=hpelite" ];

  users.users.${userName}.openssh.authorizedKeys.keys = [ (builtins.readFile ./authorized_keys) ];
  # Set the account password privately at install time, never in the repo.
  users.mutableUsers = true;
  services.openssh.settings.PermitRootLogin = lib.mkForce "no";
}
