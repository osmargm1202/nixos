{ config, inputs, lib, pkgs, ... }:
let
  enabled = config.orgm.multiDesktop.enable or false;
  ryoku = inputs.ryoku.packages.${pkgs.stdenv.hostPlatform.system};
  providers = (import ../ryoku/provider-compat.nix { inherit inputs pkgs lib; }).packages;
  niri = pkgs.niri;
  desktopData = "${ryoku.ryoku-desktop-data}/share/ryoku";
  qml = lib.makeSearchPath "lib/qt-6/qml" [
    ryoku.ryoku-qml
    pkgs.qt6.qtmultimedia
    pkgs.qt6.qt5compat
    pkgs.kdePackages.syntax-highlighting
  ];
  runtime = (with ryoku; [
    ryoku-shell ryoku-hub ryoku-helpers ryoku-ryogami
    ryoku-ryostore ryoku-matugen ryoku-desktop-data
  ]) ++ (with pkgs; [
    niri xwayland-satellite kitty nautilus
    coreutils gnugrep gnused gawk procps findutils util-linux systemd dbus bash jq
    grim slurp wl-clipboard hyprlock brightnessctl playerctl networkmanager
    pipewire wireplumber pulseaudio bluez upower imagemagick libnotify
  ]) ++ [ ryokuCli providers.ryoku-wm-niri (import ../sway/quickshell.nix { inherit pkgs; }) ];
  environment = {
    XDG_CONFIG_HOME = "%h/.config/orgm-ryoku-niri";
    XDG_STATE_HOME = "%h/.local/state/orgm-ryoku-niri";
    XDG_CACHE_HOME = "%h/.cache/orgm-ryoku-niri";
    DCONF_PROFILE = "${pkgs.writeText "orgm-ryoku-niri-dconf" "user-db:orgm-ryoku-niri\n"}";
    QML_IMPORT_PATH = qml;
    QML2_IMPORT_PATH = qml;
    RYOKU_I18N_DIR = "${desktopData}/i18n";
    RYOKU_POLKIT_AGENT = "1";
    RYOKU_SYSTEM_UPDATES_EXTERNAL = "1";
  };
  initialConfig = pkgs.runCommand "orgm-ryoku-niri-config" { } ''
    mkdir -p "$out"
    cp -r ${desktopData}/config/{niri,quickshell,matugen} "$out/"
    chmod -R u+w "$out"
    cat > "$out/niri/autostart.kdl" <<'EOF'
    spawn-sh-at-startup "dbus-update-activation-environment --systemd WAYLAND_DISPLAY NIRI_SOCKET XDG_CURRENT_DESKTOP; systemctl --user start ryoku-session.target"
    EOF
    sed -i '/^include "user.kdl"/i include "orgm-gpu.kdl"\ninclude "orgm-keys.kdl"' "$out/niri/config.kdl"
    cp ${./orgm-keys.kdl} "$out/niri/orgm-keys.kdl"
  '';
  ryokuCli = pkgs.writeShellScriptBin "ryoku" ''
    export RYOKU_CONFIG_BASE=${initialConfig}
    export RYOKU_I18N_DIR=${desktopData}/i18n
    export RYOKU_UPDATE_BACKEND=nix
    export RYOKU_SYSTEM_UPDATES_EXTERNAL=1
    exec ${ryoku.ryoku-cli}/bin/.ryoku-wrapped "$@"
  '';
  start = pkgs.writeShellApplication {
    name = "orgm-ryoku-niri-session";
    runtimeInputs = runtime;
    text = ''
      unset HYPRLAND_INSTANCE_SIGNATURE SWAYSOCK
      export XDG_CONFIG_HOME="$HOME/.config/orgm-ryoku-niri"
      export XDG_STATE_HOME="$HOME/.local/state/orgm-ryoku-niri"
      export XDG_CACHE_HOME="$HOME/.cache/orgm-ryoku-niri"
      export QML_IMPORT_PATH=${qml}
      export QML2_IMPORT_PATH=${qml}

      umask 077
      mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"
      exec 9>"$XDG_STATE_HOME/login.lock"
      flock -n 9
      if [[ ! -e "$XDG_STATE_HOME/imported-preferences" ]]; then
        if [[ -d "$HOME/.config/ryoku" ]]; then
          mkdir -p "$XDG_CONFIG_HOME/ryoku"
          cp --update=none -a "$HOME/.config/ryoku/." "$XDG_CONFIG_HOME/ryoku/"
        fi
        mkdir -p "$XDG_CONFIG_HOME/niri"
        for file in keyboard.kdl monitors_user.kdl user.kdl; do
          if [[ -f "$HOME/.config/niri/$file" ]]; then
            cp --update=none "$HOME/.config/niri/$file" "$XDG_CONFIG_HOME/niri/$file"
          fi
        done
        touch "$XDG_STATE_HOME/imported-preferences"
      fi
      ryoku materialize
      find "$XDG_CONFIG_HOME/niri" -maxdepth 1 -type f -exec chmod u+w {} +
      nvidia_render=false
      other_render=false
      for driver in /sys/class/drm/renderD*/device/driver; do
        [[ -L "$driver" ]] || continue
        if [[ $(basename "$(readlink -f "$driver")") == nvidia ]]; then
          nvidia_render=true
        else
          other_render=true
        fi
      done
      # Use Ryoku's NVIDIA-only workaround without touching the editable gpu.kdl.
      gpu="$XDG_CONFIG_HOME/niri/orgm-gpu.kdl"
      if "$nvidia_render" && ! "$other_render"; then
        cat > "$gpu" <<'EOF'
      debug {
          disable-cursor-plane
          emulate-zero-presentation-time
      }
      EOF
      else
        : > "$gpu"
      fi
      ryoku-wm-niri apply "$XDG_CONFIG_HOME/ryoku/desktop.json"
      niri validate

      unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME QML_IMPORT_PATH QML2_IMPORT_PATH
      export PATH="$HOME/.local/bin:/run/wrappers/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin"
      XDG_CURRENT_DESKTOP=niri ${niri}/bin/niri-session
    '';
  };
  launch = pkgs.writeShellScriptBin "orgm-niri-launch" ''
    unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME QML_IMPORT_PATH QML2_IMPORT_PATH DCONF_PROFILE
    export PATH="$HOME/.local/bin:/run/wrappers/bin:/run/current-system/sw/bin:$PATH"
    exec "$@"
  '';
  sessionPackage = pkgs.symlinkJoin {
    name = "niri-ryoku-session";
    paths = [ niri start launch ];
    passthru.providedSessions = [ "niri-ryoku" ];
    postBuild = ''
      rm "$out/share/wayland-sessions/niri.desktop"
      cat > "$out/share/wayland-sessions/niri-ryoku.desktop" <<'EOF'
      [Desktop Entry]
      Name=Niri · Ryoku
      Comment=Ryoku desktop on the Niri compositor
      Exec=${start}/bin/orgm-ryoku-niri-session
      TryExec=${start}/bin/orgm-ryoku-niri-session
      Type=Application
      DesktopNames=niri
      EOF
    '';
  };
  sessionService = description: command: {
    inherit description environment;
    path = runtime;
    wantedBy = [ "ryoku-session.target" ];
    partOf = [ "ryoku-session.target" "niri.service" ];
    unitConfig.ConditionEnvironment = "NIRI_SOCKET";
    serviceConfig = {
      ExecStart = command;
      Restart = "on-failure";
      RestartSec = 2;
    };
  };
in
{
  config = lib.mkIf enabled {
    orgm.hyprland.personalSession = true;
    programs.niri = {
      enable = true;
      package = sessionPackage;
    };
    systemd.user.targets.ryoku-session = {
      description = "Ryoku desktop services on Niri";
      partOf = [ "niri.service" ];
    };
    systemd.user.services = {
      niri = {
        environment = environment // {
          PATH = "${lib.makeBinPath runtime}:%h/.local/bin:/run/wrappers/bin:/run/current-system/sw/bin";
        };
      };
      ryoku-shell = sessionService "Ryoku shell" "${ryoku.ryoku-shell}/bin/ryoku-shell daemon";
      ryogami = sessionService "Ryoku wallpaper and palette" "${ryoku.ryoku-ryogami}/bin/ryogami";
    };
  };
}
