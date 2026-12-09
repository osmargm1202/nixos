# Installer USB for the HP Elite x2 1012 G2, which has no Ethernet port.
# Wi-Fi (Intel 8265, iwlwifi) with NetworkManager; USB Ethernet, Android and
# iPhone tethering drivers are in the kernel; SSH is open with the owner's key so
# nixos-anywhere can install from the PC once the tablet has any network.
#   nix build .#nixosConfigurations.hpelite-installer.config.system.build.isoImage
{ config, lib, pkgs, modulesPath, ... }:
{
  imports = [ (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix") ];

  nixpkgs.hostPlatform = "x86_64-linux";
  image.fileName = lib.mkForce "hpelite-installer.iso";

  # The minimal ISO ships wpa_supplicant only; NetworkManager gives `nmtui`.
  networking.wireless.enable = lib.mkForce false;
  networking.networkmanager.enable = true;
  hardware.enableRedistributableFirmware = true;
  # iPhone USB tethering needs usbmuxd.
  services.usbmuxd.enable = true;

  services.openssh = {
    enable = true;
    settings.PermitRootLogin = lib.mkForce "prohibit-password";
  };
  users.users.root.openssh.authorizedKeys.keys = [ (builtins.readFile ./authorized_keys) ];
  users.users.nixos.openssh.authorizedKeys.keys = [ (builtins.readFile ./authorized_keys) ];

  environment.systemPackages = with pkgs; [
    iw
    pciutils
    usbutils
    ethtool
    git
    parted
    smartmontools
  ];
}
