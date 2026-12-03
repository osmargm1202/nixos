{ config, lib, userName, ... }:
{
  imports = [ ../../profiles/gnome/login-background.nix ../../profiles/gnome/shortcuts.nix ];
  orgm.gdm.wallpaperSource = "${config.users.users.${userName}.home}/.config/background";

  # Keep Envy's existing Synaptics policy. Only Qylock uses this reader.
  programs.dconf.profiles.gdm.databases = lib.mkIf config.services.displayManager.gdm.enable [
    {
      settings = {
        "org/gnome/login-screen".enable-fingerprint-authentication = false;
        "org/gnome/desktop/peripherals/keyboard" = {
          remember-numlock-state = true;
          numlock-state = true;
        };
      };
    }
  ];
  security.pam.services.gdm-fingerprint.text = lib.mkIf config.services.displayManager.gdm.enable
    (lib.mkForce "auth requisite ${config.security.pam.package}/lib/security/pam_deny.so\n");
}
