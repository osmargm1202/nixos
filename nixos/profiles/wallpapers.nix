{ config, lib, pkgs, userName, ... }:
let
  seed = pkgs.writeShellApplication {
    name = "orgm-wallpaper-seed";
    runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.gnutar pkgs.gzip pkgs.util-linux ];
    text = ''
      pictures="$HOME/Pictures"
      target="$pictures/Wallpapers"
      present() {
        [[ -e "$target" || -L "$target" || -e "$pictures/wallpapers" || -L "$pictures/wallpapers" ]]
      }
      if present; then exit 0; fi
      mkdir -p "$pictures"
      exec 9>"$pictures/.orgm-wallpaper-seed.lock"
      flock 9
      if present; then exit 0; fi
      stage=$(mktemp -d "$pictures/.wallpaper-seed.XXXXXX")
      trap 'rm -rf -- "$stage"' EXIT
      mkdir "$stage/files"
      curl --fail --silent --show-error --retry 2 --connect-timeout 15 --max-time 1800 \
        https://codeload.github.com/osmargm1202/wallpapers/tar.gz/32b17d0f886b551e7f99bd38e76743ad3cd3a0da \
        --output "$stage/wallpapers.tar.gz"
      tar -xzf "$stage/wallpapers.tar.gz" --directory "$stage/files" --strip-components=1
      if ! present; then mv -T --no-clobber "$stage/files" "$target"; fi
    '';
  };
  enabled = config.programs.sway.enable || config.programs.hyprland.enable
    || config.services.xserver.windowManager.i3.enable
    || ((config.orgm.i3LightSession.enable or false)
      && (config.services.displayManager.gdm.enable || config.services.displayManager.sddm.enable));
in {
  home-manager.users.${userName} = lib.mkIf enabled ({ lib, ... }: {
    systemd.user.services.orgm-wallpaper-seed = {
      Unit = {
        Description = "Copy the initial ORGM wallpaper library";
        ConditionPathExists = [ "!%h/Pictures/Wallpapers" "!%h/Pictures/wallpapers" ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe seed;
        TimeoutStartSec = "45min";
      };
      Install.WantedBy = [ "default.target" ];
    };
    home.activation.orgmWallpaperSeed = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
      runtime="/run/user/$(id -u)"
      if [[ -S "$runtime/bus" ]]; then
        $DRY_RUN_CMD env XDG_RUNTIME_DIR="$runtime" DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" \
          ${pkgs.systemd}/bin/systemctl --user start --no-block orgm-wallpaper-seed.service
      fi
    '';
  });
}
