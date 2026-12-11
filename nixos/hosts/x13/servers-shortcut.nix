{ config, lib, pkgs, userName, ... }:
let
  # The script lives in the dotfiles (programs/kitty/.local/bin/kitty-servidores).
  launcher = pkgs.writeShellScript "gnome-servers-shortcut" ''
    exec "${config.users.users.${userName}.home}/.local/bin/kitty-servidores"
  '';
  python = pkgs.python3.withPackages (ps: [ ps.pygobject3 ]);
  merge = pkgs.writeShellScript "gnome-servers-shortcut-merge" ''
    export GI_TYPELIB_PATH=${pkgs.glib.out}/lib/girepository-1.0
    export GSETTINGS_SCHEMA_DIR=${pkgs.gnome-settings-daemon}/share/gsettings-schemas/${pkgs.gnome-settings-daemon.name}/glib-2.0/schemas
    exec ${python}/bin/python3 ${./servers-shortcut-enable.py}
  '';
in {
  home-manager.users.${userName} = lib.mkIf config.services.desktopManager.gnome.enable ({ lib, ... }: {
    dconf.settings."org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/servidores" = {
      name = "Terminal con los servidores";
      binding = "<Super><Shift>Return";
      command = "${launcher}";
    };
    # Merge the list instead of replacing unrelated user-defined shortcuts.
    home.activation.serversShortcut = lib.hm.dag.entryAfter [ "dconfSettings" ] ''
      if [ -S "/run/user/$(id -u)/bus" ]; then
        $DRY_RUN_CMD env XDG_RUNTIME_DIR="/run/user/$(id -u)" \
          DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus" ${merge}
      fi
    '';
    systemd.user.services.gnome-servers-shortcut = {
      Unit = {
        Description = "Merge GNOME servers terminal shortcut";
        After = [ "graphical-session-pre.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = { Type = "oneshot"; ExecStart = "${merge}"; };
      Install.WantedBy = [ "gnome-session.target" ];
    };
  });
}
