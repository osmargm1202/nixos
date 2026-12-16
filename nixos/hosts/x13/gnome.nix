{ config, lib, pkgs, userName, ... }:
{
  imports = [ ../../profiles/gnome.nix ./native-desktop.nix ./fingerprint.nix ./bitwarden.nix ];
  home-manager.users.${userName} = { lib, ... }: {
    xdg.configFile."autostart/com.nextcloud.desktopclient.nextcloud.desktop" =
      lib.mkIf config.services.desktopManager.gnome.enable {
        text = ''
          [Desktop Entry]
          Type=Application
          Name=Nextcloud
          Exec=${lib.getExe pkgs.nextcloud-client} --background
          OnlyShowIn=GNOME;
        '';
      };
    dconf.settings = {
      # Let GNOME's sliders go past 100% (up to 150%).
      "org/gnome/desktop/sound".allow-volume-above-100-percent = true;
    };
  };
}
