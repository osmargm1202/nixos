# Same GNOME selection as the X13 minus its Goodix fingerprint reader (this tablet
# has none). Shell 50 handling mirrors ../x13/gnome.nix.
{ config, lib, pkgs, userName, ... }:
let
  base = import ../../profiles/gnome.nix { inherit lib pkgs; };
  isExtension = package: package ? extensionUuid;
in
base // {
  # Shell 50 hosts: the legacy UI Improvements extension is not compatible.
  orgm.gnome.keepLegacyUiExtension = false;
  imports = base.imports ++ [
    ../../profiles/gnome/shortcuts.nix
    ../x13/native-desktop.nix
    ../../profiles/gnome/login-background.nix
    ../x13/bitwarden.nix
  ];
  environment = base.environment // {
    systemPackages = builtins.filter (p: !(isExtension p)) base.environment.systemPackages;
  };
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
      "org/gnome/desktop/sound".allow-volume-above-100-percent = true;
    };
  };
}
