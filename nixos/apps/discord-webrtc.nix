{
  lib,
  writeShellApplication,
  flatpak,
}:

let
  appId = "com.discordapp.Discord";
  policy = "--force-webrtc-ip-handling-policy=default_public_and_private_interfaces";
in
writeShellApplication {
  name = "discord";
  text = ''
    flatpak_bin="''${FLATPAK_BIN:-${lib.getExe flatpak}}"
    desktop="''${XDG_CURRENT_DESKTOP:-}"
    # Electron needs the GPU on every desktop. A local override with
    # devices=!all (Flatseal) removes /dev/dri: EGL fails and Discord exits
    # at startup or shows an "Error" box, so request it explicitly.
    flatpak_args=(--device=dri)
    args=()
    # The Flatpak may run without the Wayland socket (sockets=!wayland), and
    # ELECTRON_OZONE_PLATFORM_HINT=auto then picks Wayland and exits at start.
    if [[ ":''${desktop,,}:" =~ :(gnome|hyprland): && -n "''${DISPLAY:-}" ]]; then
      flatpak_args+=(--env=ELECTRON_OZONE_PLATFORM_HINT=x11)
      args+=(--ozone-platform=x11)
    fi

    if ! "$flatpak_bin" info ${appId} >/dev/null 2>&1; then
      printf 'Discord Flatpak %s is not installed\n' ${appId} >&2
      exit 1
    fi

    has_required=false
    for arg in "$@"; do
      case "$arg" in
        --force-webrtc-ip-handling-policy=*)
          if [[ "$arg" == "${policy}" && "$has_required" == false ]]; then
            args+=("$arg")
            has_required=true
          fi
          ;;
        *)
          args+=("$arg")
          ;;
      esac
    done

    if [[ "$has_required" == false ]]; then
      args+=("${policy}")
    fi

    exec "$flatpak_bin" run "''${flatpak_args[@]}" ${appId} "''${args[@]}"
  '';
  meta.mainProgram = "discord";
}
