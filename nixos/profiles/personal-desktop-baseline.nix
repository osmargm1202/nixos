{ config, lib, pkgs, userName, ... }:
let
  dotfiles = ../../dotfiles/config;
  hyprctl = "${config.programs.hyprland.package}/bin/hyprctl";
  swaymsg = "${config.programs.sway.package}/bin/swaymsg";
  # Monitor layouts, workspaces, pins, palettes and wallpaper selections are
  # kept at their runtime paths outside this list.
  common = {
    hyprland = [
      ".config/hypr/hyprland.lua" ".config/hypr/lua" ".config/hypr/scripts"
      ".config/hypr/hyprlock.conf"
      ".config/waybar-hypr/config" ".config/waybar-hypr/style.css"
      ".config/waybar-hypr/orgm.css" ".config/waybar-hypr/icons"
      ".config/waybar-hypr/kbd-layout.sh" ".config/waybar-hypr/orgm-hypr.png"
      ".local/lib/orgm-wayland" ".local/bin"
    ];
    sway = [
      ".config/sway/config" ".config/sway/window-rules.conf" ".config/swayidle/config"
      ".config/waybar/config" ".config/waybar/style.css" ".config/waybar/orgm.css"
      ".config/quickshell/orgm-lock" ".config/quickshell/orgm-locks" ".local/bin"
    ];
    i3 = [
      ".config/i3/config" ".config/i3/config.d/00-base.conf"
      ".config/i3/config.d/18-osk.conf" ".config/i3/i3status.conf"
      ".config/dunst/dunstrc" ".local/bin"
    ];
    wayland = [
      ".config/quickshell/orgm-wallpapers" ".config/quickshell/orgm-desktop"
      ".config/quickshell/orgm-tablet-dock" ".config/swaync/config.json"
      ".config/swaync/style.css" ".local/lib/orgm-wayland" ".local/bin"
    ];
  };
  copyPaths = source: paths: lib.concatMapStringsSep "\n" (path: ''
    source="${source}/${path}"
    destination="$out/${path}"
    if [ -d "$source" ]; then
      mkdir -p "$destination"
      cp -r --remove-destination "$source"/. "$destination/"
    else
      mkdir -p "$(dirname "$destination")"
      cp --remove-destination "$source" "$destination"
    fi
  '') paths;
  personal = "${dotfiles}/users/osmarg/profiles";
  idleClock = "${dotfiles}/hosts/orgm/shared";
  fixed = pkgs.runCommand "orgm-desktop-fixed" { } ''
    mkdir -p "$out"
    ${lib.concatMapStringsSep "\n" (profile: copyPaths "${dotfiles}/profiles/${profile}" common.${profile}) [
      "wayland" "sway" "hyprland" "i3"
    ]}
    ${copyPaths "${personal}/hyprland" [
      ".local/bin/hypr-obsidian-open-or-focus" ".local/bin/hypr-rofi-ssh-host"
      ".local/bin/hypr-pi-prompt" ".local/bin/hypr-game-mode"
      ".local/bin/hypr-start-discord" ".local/bin/hypr-apps-menu"
      ".local/bin/hypr-system-menu" ".local/bin/hypr-main-menu"
      ".config/hypr/scripts/pi-walker-prompt.sh"
    ]}
    ${copyPaths "${personal}/i3" [ ".local/bin" ".config/i3/main-menu.conf" ]}
    ${copyPaths idleClock [ ".local/bin/orgm-idle-clock" ".config/hypr/idle-clock" ".config/hypr/hypridle.conf" ]}
    substituteInPlace "$out/.config/hypr/lua/keybindings.lua" \
      --replace-fail 'local shell_hub = "orgm-shell-preview"' 'local shell_hub = "/run/current-system/sw/bin/orgm-shell-hub"'
  '';
in
{
  imports = [
    ./multi-desktop.nix
    ./gnome/shortcuts.nix
    ./gnome/login-background.nix
    ./i3/light-session.nix
    ../hosts/orgm/i3-session.nix
  ];

  options.orgm.desktopBaseline.enable = lib.mkEnableOption "the shared personal desktop generation";
  config = lib.mkIf config.orgm.multiDesktop.enable {
    orgm.personalDesktop.enable = true;
    orgm.desktopBaseline.enable = true;
    orgm.i3LightSession.enable = lib.mkDefault true;
    environment.etc."orgm-desktop/fixed".source = fixed;

    home-manager.users.${userName} = { config, lib, ... }: {
      home.activation.orgmFixedDesktop = lib.hm.dag.entryBetween
        [ "reloadSystemd" ] [ "linkGeneration" ] ''
          $DRY_RUN_CMD ${pkgs.python3}/bin/python3 ${./install-fixed-desktop.py} \
            ${fixed} "${config.home.homeDirectory}" "${config.xdg.configHome}" "${config.xdg.stateHome}"
        '';
      home.activation.orgmReloadFixedDesktop = lib.hm.dag.entryAfter [ "orgmFixedDesktop" "reloadSystemd" ] ''
        runtime="''${XDG_RUNTIME_DIR:-/run/user/$UID}"
        for instance in "$runtime"/hypr/*; do
          [ -S "$instance/.socket.sock" ] || continue
          $DRY_RUN_CMD ${pkgs.coreutils}/bin/env XDG_RUNTIME_DIR="$runtime" \
            HYPRLAND_INSTANCE_SIGNATURE="''${instance##*/}" ${hyprctl} reload || true
          $DRY_RUN_CMD ${pkgs.coreutils}/bin/env XDG_RUNTIME_DIR="$runtime" \
            HYPRLAND_INSTANCE_SIGNATURE="''${instance##*/}" ${hyprctl} dispatch \
            'hl.dsp.exec_cmd([["$HOME/.local/bin/orgm-skwd-wallpaper" restore]])' || true
          if ${pkgs.coreutils}/bin/env XDG_RUNTIME_DIR="$runtime" \
            HYPRLAND_INSTANCE_SIGNATURE="''${instance##*/}" ${hyprctl} -j locked \
            | ${pkgs.jq}/bin/jq -e '.locked == false' >/dev/null; then
            $DRY_RUN_CMD ${pkgs.systemd}/bin/systemctl --user try-restart orgm-hyprland-idle.service || true
          fi
        done
        for socket in "$runtime"/sway-ipc.*.sock; do
          [ -S "$socket" ] || continue
          $DRY_RUN_CMD ${swaymsg} -s "$socket" reload || true
        done
        for socket in "$runtime"/i3/ipc-socket.*; do
          [ -S "$socket" ] || continue
          $DRY_RUN_CMD ${pkgs.i3}/bin/i3-msg -s "$socket" reload || true
        done
      '';
    };
  };
}
