# Share one declarative wallpaper between Osmarg's desktop/lock screen and GDM.
{ config, lib, pkgs, hostName, userName, ... }:
let
  existing = config.orgm.gdm.wallpaperSource;
  source = "${pkgs.gnome-backgrounds}/share/backgrounds/gnome/amber-d.jxl";
  image = pkgs.runCommand "${hostName}-shared-wallpaper" { nativeBuildInputs = [ pkgs.libjxl ]; } ''
    mkdir -p "$out"
    djxl ${source} "$out/background.png"
  '';
  state = "/var/lib/orgm-gdm";
  background = if existing == null then "${image}/background.png" else "${state}/background.png";
  uri = "file://${background}";
  # GLib resource overlays replace just the two CSS files, with the original
  # Shell styles preserved. No patched Shell executable or authentication code.
  theme = pkgs.runCommand "${hostName}-gdm-wallpaper" { nativeBuildInputs = [ pkgs.glib ]; } ''
    mkdir -p "$out"
    for variant in dark light; do
      css="gnome-shell-$variant.css"
      gresource extract ${pkgs.gnome-shell}/share/gnome-shell/gnome-shell-theme.gresource \
        "/org/gnome/shell/theme/$css" > "$out/$css"
      cat >> "$out/$css" <<'CSS'

    /* Match the desktop background. Leave high contrast untouched. */
    #lockDialogGroup {
      background-color: #222226;
      background-image: url("${uri}");
      background-position: center;
      background-size: cover;
      background-repeat: no-repeat;
    }
    CSS
    done
  '';
in {
  options.orgm.gdm.wallpaperSource = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Existing user-owned wallpaper to copy for the GDM greeter.";
  };
  config = lib.mkIf config.services.displayManager.gdm.enable {
  # Apply only to the GDM instance, never the user's org.gnome.Shell@user unit.
  systemd.user.services."org.gnome.Shell@gdm" = {
    overrideStrategy = "asDropin";
    restartIfChanged = false;
    # A drop-in must inherit the greeter's environment, including PATH.
    environment = lib.mkForce {};
    serviceConfig.Environment = "G_RESOURCE_OVERLAYS=/org/gnome/shell/theme=${theme}";
  };
  system.activationScripts.orgmGdmBackground = lib.mkIf (existing != null) {
    deps = [ "users" ];
    text = ''
      ${pkgs.coreutils}/bin/install -d -m 0755 ${state}
      background_tmp=$(${pkgs.coreutils}/bin/mktemp ${state}/.background.XXXXXX)
      if ${lib.getExe' pkgs.util-linux "runuser"} -u ${lib.escapeShellArg userName} -- \
        ${pkgs.ffmpeg}/bin/ffmpeg -v error -nostdin -protocol_whitelist file,pipe \
          -i ${lib.escapeShellArg existing} -frames:v 1 -f image2pipe -c:v png pipe:1 \
          > "$background_tmp" && test -s "$background_tmp"; then
        ${pkgs.coreutils}/bin/chmod 0644 "$background_tmp"
        ${pkgs.coreutils}/bin/mv -f "$background_tmp" ${background}
      elif [ ! -s ${background} ]; then
        ${pkgs.coreutils}/bin/install -m 0644 ${image}/background.png ${background}
      fi
      ${pkgs.coreutils}/bin/rm -f "$background_tmp"
    '';
  };
  home-manager.users.${userName}.dconf.settings = {
    "org/gnome/desktop/background" = {
      picture-uri = uri;
      picture-uri-dark = uri;
      picture-options = "zoom";
    };
    "org/gnome/desktop/screensaver".picture-uri = uri;
  };
  };
}
