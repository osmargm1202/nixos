# Network-boot installer (PXE/iPXE) for fifrex when no USB stick is at hand.
# Same access as the hpelite installer: SSH on, owner's key, wired DHCP.
#   nix build .#fifrex-netboot   -> bzImage, initrd, boot.ipxe
{ config, lib, pkgs, modulesPath, ... }:
{
  imports = [ (modulesPath + "/installer/netboot/netboot-minimal.nix") ];

  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "fifrex-installer";
  networking.networkmanager.enable = true;
  networking.wireless.enable = lib.mkForce false;
  hardware.enableRedistributableFirmware = true;

  services.openssh = {
    enable = true;
    settings.PermitRootLogin = lib.mkForce "prohibit-password";
  };
  users.users.root.openssh.authorizedKeys.keys = [ (builtins.readFile ../hpelite/authorized_keys) ];
  users.users.nixos.openssh.authorizedKeys.keys = [ (builtins.readFile ../hpelite/authorized_keys) ];

  environment.systemPackages = with pkgs; [ git parted smartmontools pciutils ethtool ];
}
