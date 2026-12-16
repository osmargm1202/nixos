{ config, lib, pkgs, userName, ... }:
let
  kittyLauncher = pkgs.writeShellScript "orgm-kitty-launcher" ''
    case ":''${XDG_CURRENT_DESKTOP,,}:" in
      *:gnome:*)
        exec ${lib.getExe pkgs.kitty} \
          --override hide_window_decorations=no \
          --override background_opacity=0.90 "$@"
        ;;
    esac
    exec ${lib.getExe pkgs.kitty} "$@"
  '';
  kittyDesktop = pkgs.runCommand "kitty.desktop" { } ''
    substitute ${pkgs.kitty}/share/applications/kitty.desktop "$out" \
      --replace-fail 'Exec=kitty' 'Exec=${kittyLauncher}'
  '';
in
{
  imports = [ ../../hosts/x13/focus-shortcuts.nix ../../hosts/x13/ai-shortcut.nix ../../hosts/x13/servers-shortcut.nix ];

  config = lib.mkIf config.services.desktopManager.gnome.enable {
    orgm.gnome.focusShortcutExtensions = [ pkgs.gnomeExtensions.clipboard-indicator.extensionUuid ];
    orgm.gnome.keepLegacyUiExtension = lib.mkDefault (!(config.orgm.desktopBaseline.enable or false));
    orgm.gnome.terminalDesktop = "kitty.desktop";

    nixpkgs.overlays = [
      (_: prev: {
        nautilus-open-any-terminal = prev.nautilus-open-any-terminal.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace nautilus_open_any_terminal/nautilus_open_any_terminal.py \
              --replace-fail '    Popen(cmd, cwd=filename)  # pylint: disable=consider-using-with' \
              '    if terminal == "kitty" and cmd[:1] == ["kitty"]:
                    cmd[0] = "${kittyLauncher}"
                Popen(cmd, cwd=filename)  # pylint: disable=consider-using-with'
          '';
        });
      })
    ];

    home-manager.users.${userName} = { lib, ... }: {
      xdg.dataFile."applications/kitty.desktop".source = kittyDesktop;
      dconf.settings = {
        "org/gnome/desktop/interface".cursor-theme =
          lib.mkIf (config.networking.hostName == "osmar" || (config.orgm.desktopBaseline.enable or false)) "Adwaita";
        "org/gnome/desktop/input-sources".sources = lib.mkIf (config.orgm.desktopBaseline.enable or false)
          (map lib.hm.gvariant.mkTuple [ [ "xkb" "us+altgr-intl" ] [ "xkb" "latam" ] ]);
        "org/gnome/desktop/wm/keybindings" = {
          close = [ "<Super>q" "<Alt>F4" ];
          toggle-maximized = [ "<Super>f" "<Alt>F10" ];
          toggle-fullscreen = [ "<Shift><Super>f" ];
          panel-run-dialog = [ "<Super>d" "<Alt>F2" ];
          switch-input-source = [
            "<Control><Super>space"
            "<Super>space"
            "XF86Keyboard"
          ];
        };
        "org/gnome/desktop/lockdown".disable-lock-screen = false;
        "org/gnome/desktop/screensaver".lock-enabled = true;
        "org/gnome/settings-daemon/plugins/media-keys".screensaver = [ "<Super>l" ];
        "org/gnome/shell/keybindings" = {
          toggle-message-tray = [ "<Super>m" ];
          # Area screenshot UI without a Print key (same shortcut as Hyprland/Sway/i3).
          show-screenshot-ui = [ "Print" "<Super><Shift>p" ];
        };
        "org/gnome/shell/extensions/clipboard-indicator" = {
          enable-keybindings = true;
          toggle-menu = [ "<Super>v" ];
        };
      };
    };
  };
}
