# Publish the selected GNOME wallpaper for the GDM greeter.
{ config, lib, pkgs, userName, ... }:
let
  source = "${pkgs.gnome-backgrounds}/share/backgrounds/gnome/amber-d.jxl";
  fallback = pkgs.runCommand "${config.networking.hostName}-shared-wallpaper" { nativeBuildInputs = [ pkgs.libjxl ]; } ''
    mkdir -p "$out"
    djxl ${source} "$out/background.png"
  '';
  state = "/var/lib/orgm-gdm/${userName}";
  background = "${state}/background.png";
  python = pkgs.python3.withPackages (ps: [ ps.pygobject3 ]);
  sync = pkgs.writeShellApplication {
    name = "orgm-gdm-wallpaper";
    runtimeInputs = [ pkgs.libjxl ];
    text = ''
      export GI_TYPELIB_PATH=${lib.makeSearchPath "lib/girepository-1.0" [
        pkgs.glib.out pkgs.gdk-pixbuf pkgs.gnome-desktop pkgs.gsettings-desktop-schemas
        pkgs.gtk4 pkgs.pango.out pkgs.harfbuzz pkgs.gobject-introspection
      ]}
      export GSETTINGS_SCHEMA_DIR=${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}/glib-2.0/schemas
      export GDK_PIXBUF_MODULE_FILE=${pkgs.librsvg}/${pkgs.gdk-pixbuf.binaryDir}/loaders.cache
      exec ${python}/bin/python3 ${./login-background-sync.py} "$@"
    '';
  };
  migratedKeys = [
    "/org/gnome/desktop/background/picture-uri"
    "/org/gnome/desktop/background/picture-uri-dark"
    "/org/gnome/desktop/background/picture-options"
    "/org/gnome/desktop/screensaver/picture-uri"
  ];
  # GLib resource overlays replace just the two CSS files, with the original
  # Shell styles preserved. No patched Shell executable or authentication code.
  theme = pkgs.runCommand "orgm-gdm-wallpaper-theme" { nativeBuildInputs = [ pkgs.glib ]; } ''
    mkdir -p "$out"
    for variant in dark light; do
      css="gnome-shell-$variant.css"
      gresource extract ${pkgs.gnome-shell}/share/gnome-shell/gnome-shell-theme.gresource \
        "/org/gnome/shell/theme/$css" > "$out/$css"
      cat >> "$out/$css" <<'CSS'

    /* Display the wallpaper selected in the GNOME desktop. */
    #lockDialogGroup {
      background-color: #222226;
      background-image: url("file://${background}");
      background-position: center;
      background-size: cover;
      background-repeat: no-repeat;
    }
    CSS
    done
  '';
in lib.mkIf (config.services.displayManager.gdm.enable && config.services.desktopManager.gnome.enable) {
  # Apply only to the GDM instance, never the user's org.gnome.Shell@user unit.
  systemd.user.services."org.gnome.Shell@gdm" = {
    overrideStrategy = "asDropin";
    restartIfChanged = false;
    # A drop-in must inherit the greeter's environment, including PATH.
    environment = lib.mkForce {};
    serviceConfig.Environment = "G_RESOURCE_OVERLAYS=/org/gnome/shell/theme=${theme}";
  };
  systemd.tmpfiles.rules = [
    "d /var/lib/orgm-gdm 0755 root root -"
    "d ${state} 0755 ${userName} root -"
  ];
  home-manager.users.${userName} = { lib, ... }: {
    systemd.user.services.orgm-gdm-wallpaper = {
      Unit = {
        Description = "Share the current GNOME wallpaper with GDM";
        PartOf = [ "gnome-session.target" ];
      };
      Service = {
        ExecStart = "${lib.getExe sync} ${background}";
        Restart = "on-failure";
        NoNewPrivileges = true;
      };
      Install.WantedBy = [ "gnome-session.target" ];
    };
    # Home Manager resets keys it stops managing. Keep the previous values as
    # user preferences, including choices made since the previous activation.
    home.activation.captureGnomeWallpaper = lib.hm.dag.entryBefore [ "dconfSettings" ] ''
      declare -A orgmGdmSaved=()
      for key in ${lib.escapeShellArgs migratedKeys}; do
        orgmGdmSaved["$key"]=$(${pkgs.dconf}/bin/dconf read "$key")
      done
    '';
    home.activation.restoreGnomeWallpaper = lib.hm.dag.entryAfter [ "dconfSettings" ] ''
      for key in "''${!orgmGdmSaved[@]}"; do
        if [[ -n "''${orgmGdmSaved[$key]}" && -z "$(${pkgs.dconf}/bin/dconf read "$key")" ]]; then
          if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
            run ${pkgs.dconf}/bin/dconf write "$key" "''${orgmGdmSaved[$key]}"
          else
            run ${pkgs.dbus}/bin/dbus-run-session --dbus-daemon=${pkgs.dbus}/bin/dbus-daemon \
              ${pkgs.dconf}/bin/dconf write "$key" "''${orgmGdmSaved[$key]}"
          fi
        fi
      done
    '';
    # Keep the old X13 store URI valid after garbage collection.
    xdg.dataFile."orgm-gdm/legacy-background.png".source = "${fallback}/background.png";
  };
}
