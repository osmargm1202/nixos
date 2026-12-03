{ config, lib, pkgs, userName, ... }:
{
  imports = [ ../../hosts/x13/focus-shortcuts.nix ../../hosts/x13/ai-shortcut.nix ];

  config = lib.mkIf config.services.desktopManager.gnome.enable {
    orgm.gnome.focusShortcutExtensions = [ pkgs.gnomeExtensions.clipboard-indicator.extensionUuid ];
    orgm.gnome.keepLegacyUiExtension = config.networking.hostName != "x13";

    home-manager.users.${userName}.dconf.settings = {
      "org/gnome/desktop/wm/keybindings".switch-input-source = [
        "<Control><Super>space"
        "<Super>space"
        "XF86Keyboard"
      ];
      "org/gnome/desktop/lockdown".disable-lock-screen = false;
      "org/gnome/desktop/screensaver".lock-enabled = true;
      "org/gnome/settings-daemon/plugins/media-keys".screensaver = [ "<Super>l" ];
      "org/gnome/shell/keybindings".toggle-message-tray = [ "<Super>m" ];
      "org/gnome/shell/extensions/clipboard-indicator" = {
        enable-keybindings = true;
        toggle-menu = [ "<Super>v" ];
      };
    };
  };
}
