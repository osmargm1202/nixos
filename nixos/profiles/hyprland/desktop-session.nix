{ config, inputs, lib, pkgs, userName, ... }:
let
  home = config.users.users.${userName}.home;
  enabled = config.programs.hyprland.enable;
  multiDesktop = config.orgm.multiDesktop.enable or false;
  target = "orgm-hyprland-session.target";
  # orgm-shell-preview writes this file while another shell (Noctalia, Caelestia,
  # ML4W, HyDE, MinFlair, Lickintosh) owns the screen. ORGM's own bar, dock and clocks must not
  # start then: a switch, resume or target restart would stack them on top of it.
  otherShellActive = "!%t/orgm-shell-preview.mode";
  shellOwned = [ "orgm-hyprland-waybar" "orgm-hyprland-dock" "orgm-desktop-widgets" "orgm-hyprland-media-idle" ];
in
{
  imports = [ ../sway/qylock.nix ];
  systemd.user.targets.orgm-hyprland-session = lib.mkIf enabled {
    description = "Hyprland desktop services (owned by compositor event socket)";
    bindsTo = [ "graphical-session.target" ];
    wants = [ "graphical-session-pre.target" ];
    after = [ "graphical-session-pre.target" ];
  };
  # Editable tray launchers from previous generations may still start this.
  systemd.user.targets.nixos-fake-graphical-session.partOf = lib.mkIf enabled [ target ];
  systemd.user.services = lib.mkIf enabled (lib.mapAttrs (name: spec: {
    description = spec.description;
    partOf = [ target ];
    wantedBy = [ target ];
    aliases = lib.optional (spec ? busName) "swaync.service";
    unitConfig = {
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    } // lib.optionalAttrs (builtins.elem name shellOwned) {
      ConditionPathExists = otherShellActive;
    };
    environment = {
      PATH = lib.mkForce "${home}/.local/bin:/run/wrappers/bin:/etc/profiles/per-user/${userName}/bin:/run/current-system/sw/bin";
    } // lib.optionalAttrs (spec ? waybarBin) {
      WAYBAR_BIN = spec.waybarBin;
    } // lib.optionalAttrs (spec ? dockBin) {
      NWG_DOCK_BIN = spec.dockBin;
    };
    serviceConfig = {
      ExecStart = spec.command;
      Restart = "on-failure";
      RestartSec = 2;
    } // lib.optionalAttrs (spec ? busName) {
      Type = "dbus";
      BusName = spec.busName;
    } // lib.optionalAttrs (spec ? preStart) {
      ExecStartPre = spec.preStart;
    };
  }) (lib.filterAttrs (name: _: !multiDesktop || !(builtins.elem name [
    "orgm-hyprland-notifications" "orgm-desktop-widgets"
  ])) ({
    orgm-hyprland-menus = { description = "Preloaded Quickshell desktop menus"; command = "${home}/.local/bin/orgm-hyprland-desktop menus-daemon"; };
    orgm-desktop-widgets = { description = "Ryoku-derived desktop clock and calendar"; command = "${home}/.local/bin/orgm-desktop-widgets daemon"; };
    orgm-hyprland-notifications = { description = "Desktop notification center"; command = "${pkgs.swaynotificationcenter}/bin/swaync"; busName = "org.freedesktop.Notifications"; };
    orgm-hyprland-waybar = { description = "Sway-style Hyprland status bar"; command = "${home}/.local/bin/waybar-watch ${home}/.config/waybar-hypr"; waybarBin = "${import ./waybar.nix { inherit pkgs; }}/bin/waybar"; };
    orgm-hyprland-dock = { description = "Hyprland application dock"; command = "${home}/.local/bin/hypr-nwg-dock"; dockBin = "${import ./nwg-dock.nix { inherit pkgs inputs; }}/bin/nwg-dock-hyprland"; };
    # Installing the agent only exposes its vendor unit; our compositor-owned
    # target must start it too, so pkexec can request a graphical password.
    hyprpolkitagent = { description = "Hyprland graphical authentication"; command = "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent"; };
    orgm-hyprland-idle = {
      description = "Idle screen lock";
      command = "${pkgs.hypridle}/bin/hypridle";
      preStart = pkgs.writeShellScript "orgm-hyprland-clear-rgb-idle" ''
        ${pkgs.coreutils}/bin/rm -f "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/wonder-rgb.idle"
      '';
    };
    orgm-hyprland-clipboard = { description = "Clipboard history"; command = "${pkgs.wl-clipboard}/bin/wl-paste --watch ${pkgs.cliphist}/bin/cliphist store"; };
  } // lib.optionalAttrs ((config.orgm.desktopBaseline.enable or false) || builtins.elem config.networking.hostName [ "orgm" "osmar" ]) {
    orgm-hyprland-media-idle = { description = "Idle clock and media inhibitor"; command = "${home}/.local/bin/orgm-idle-clock daemon"; };
  })));
  environment.systemPackages = [ (import ../sway/quickshell.nix { inherit pkgs; }) pkgs.swaynotificationcenter pkgs.hyprshot pkgs.ffmpeg ];
}
