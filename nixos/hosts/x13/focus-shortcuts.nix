{ config, lib, pkgs, userName, ... }:
let
  uuid = "x13-focus-shortcuts@orgm.local";
  extension = pkgs.runCommand "x13-focus-shortcuts" { nativeBuildInputs = [ pkgs.glib ]; } ''
    mkdir -p $out
    cp -r ${./focus-shortcuts}/* $out/
    chmod -R u+w $out
    substituteInPlace $out/extension.js \
      --replace-fail "'org.gnome.Console.desktop'" "'${config.orgm.gnome.terminalDesktop}'"
    ${lib.optionalString config.orgm.browser.enable ''
      substituteInPlace $out/extension.js --replace-fail "'firefox.desktop'" "'brave-origin.desktop'"
    ''}
    glib-compile-schemas --strict $out/schemas
  '';
  python = pkgs.python3.withPackages (ps: [ ps.pygobject3 ]);
  arguments = lib.escapeShellArgs (
    lib.optional config.orgm.gnome.keepLegacyUiExtension "--keep-legacy-ui-extension"
    ++ config.orgm.gnome.focusShortcutExtensions
  );
in {
  options.orgm.gnome.focusShortcutExtensions = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    description = "GNOME extension UUIDs enabled alongside the focus shortcuts.";
  };
  options.orgm.gnome.keepLegacyUiExtension = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Keep any existing GNOME UI Improvements selection when enabling the shortcuts.";
  };
  options.orgm.gnome.terminalDesktop = lib.mkOption {
    type = lib.types.str;
    default = "org.gnome.Console.desktop";
    description = "Desktop entry focused or launched by the GNOME terminal shortcut.";
  };
  config.home-manager.users.${userName} = lib.mkIf config.services.desktopManager.gnome.enable {
    dconf.settings."org/gnome/desktop/wm/keybindings".close = lib.mkDefault [ "<Super>q" ];
    dconf.settings."org/gnome/desktop/wm/preferences".mouse-button-modifier =
      lib.mkIf (config.orgm.multiDesktop.enable or false) "<Super>";
    dconf.settings."org/gnome/shell/extensions/x13-focus-shortcuts".focus-games-on-attention =
      lib.mkIf (config.orgm.multiDesktop.enable or false) true;
    xdg.dataFile."gnome-shell/extensions/${uuid}".source = extension;
    # Shell discovers the installed extension at the next login. Do not restart
    # it, use Eval, or replace the user's manually selected extension list.
    systemd.user.services.x13-focus-shortcuts = {
      Unit = {
        Description = "Merge X13 GNOME shortcut extension selection";
        After = [ "graphical-session-pre.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "oneshot";
        Environment = "GI_TYPELIB_PATH=${pkgs.glib.out}/lib/girepository-1.0";
        ExecStart = "${python}/bin/python3 ${./focus-shortcuts/enable.py} ${arguments}";
      };
      Install.WantedBy = [ "gnome-session.target" ];
    };
  };
}
