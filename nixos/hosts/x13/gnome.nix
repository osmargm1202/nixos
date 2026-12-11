{ config, lib, pkgs, userName, ... }:
let
  base = import ../../profiles/gnome.nix { inherit lib pkgs; };
  isExtension = package: package ? extensionUuid;
in
base // {
  # Shell 50 hosts: the legacy UI Improvements extension is not compatible.
  orgm.gnome.keepLegacyUiExtension = false;
  imports = base.imports
    ++ [ ../../profiles/gnome/shortcuts.nix ./native-desktop.nix ../../profiles/gnome/login-background.nix ./fingerprint.nix ./bitwarden.nix ];
  # Preserve shared settings; only relocate compatible extension packages.
  environment = base.environment // {
    systemPackages = builtins.filter (p: !(isExtension p)) base.environment.systemPackages;
  };
  # Locked release 25 supports Shell 45–49, but this host selects Shell 50.
  # Other hosts keep their shared package selection unchanged.
  home-manager.users.${userName} = { lib, ... }: {
    home.packages = builtins.filter
      (p: isExtension p && p.extensionUuid != "gnome-ui-tune@itstime.tech")
      base.environment.systemPackages;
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
      "org/gnome/desktop/input-sources".sources = map lib.hm.gvariant.mkTuple [
        [ "xkb" "us" ]
        [ "xkb" "latam" ]
      ];
      # Let GNOME's sliders go past 100% (up to 150%).
      "org/gnome/desktop/sound".allow-volume-above-100-percent = true;
    };
  };
}
