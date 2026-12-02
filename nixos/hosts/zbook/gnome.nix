{ pkgs, userName, ... }:
let
  base = import ../../profiles/gnome.nix { inherit pkgs; };
  isExtension = package: package ? extensionUuid;
  compatibleExtensions = builtins.filter
    (package: isExtension package && package.extensionUuid != "gnome-ui-tune@itstime.tech")
    base.environment.systemPackages;
in
base // {
  imports = base.imports ++ [
    ../x13/focus-shortcuts.nix
    ../x13/ai-shortcut.nix
  ];
  environment = base.environment // {
    systemPackages = builtins.filter (package: !isExtension package) base.environment.systemPackages;
  };
  orgm.gnome.focusShortcutExtensions = map (package: package.extensionUuid) (with pkgs.gnomeExtensions; [
    appindicator caffeine clipboard-indicator dash-to-dock removable-drive-menu system-monitor tiling-shell
  ]);
  home-manager.users.${userName} = { lib, ... }: {
    home.packages = compatibleExtensions;
    dconf.settings = {
      "org/gnome/desktop/input-sources".sources = map lib.hm.gvariant.mkTuple [
        [ "xkb" "us" ]
        [ "xkb" "latam" ]
      ];
      "org/gnome/desktop/wm/keybindings".switch-input-source = [
        "<Control><Super>space"
        "<Super>space"
        "XF86Keyboard"
      ];
      "org/gnome/shell/keybindings".toggle-message-tray = [ "<Super>m" ];
      "org/gnome/shell/extensions/clipboard-indicator" = {
        enable-keybindings = true;
        toggle-menu = [ "<Super>v" ];
      };
    };
  };
}
