{ config, lib, pkgs, profileName, userName, ... }:
let
  waylandTargets = [ "sway-session.target" "orgm-hyprland-session.target" ];
  waylandService = {
    partOf = waylandTargets;
    wantedBy = waylandTargets;
    environment.PATH = lib.mkForce
      "${config.users.users.${userName}.home}/.local/bin:/run/wrappers/bin:/etc/profiles/per-user/${userName}/bin:/run/current-system/sw/bin";
    unitConfig.ConditionEnvironment = [ "|SWAYSOCK" "|HYPRLAND_INSTANCE_SIGNATURE" ];
    serviceConfig = { Restart = "on-failure"; RestartSec = 2; };
  };
in
{
  imports = [ ./sway/sway.nix ];
  options.orgm.multiDesktop.enable = lib.mkEnableOption "shared GDM desktop sessions";
  config = lib.mkMerge [
    {
      orgm.multiDesktop.enable = lib.mkDefault true;
      services.displayManager.defaultSession = lib.mkOverride 40 null;
      xdg.portal.config.common.default = lib.mkForce [ "gtk" ];
    }
    (lib.mkIf config.orgm.multiDesktop.enable {
      services.xserver.enable = lib.mkOverride 80 true;
      services.displayManager = {
        autoLogin.enable = lib.mkForce false;
        sddm.enable = lib.mkForce false;
        gdm.enable = true;
      };
      # Keep the portal scoped to the selected desktop.
      xdg.portal.config = {
        gnome.default = [ "gnome" "gtk" ];
        gnome."org.freedesktop.impl.portal.Secret" = "gnome-keyring";
        sway.default = [ "gtk" ];
        sway."org.freedesktop.impl.portal.ScreenCast" = "wlr";
        sway."org.freedesktop.impl.portal.Screenshot" = "wlr";
        i3.default = [ "gtk" ];
      };
      xdg.terminal-exec.settings = {
        GNOME = [ "org.gnome.Console.desktop" ];
        sway = [ "kitty.desktop" ];
      };
      environment.systemPackages = [ pkgs.thunar ];
      systemd.user.services = {
        orgm-desktop-widgets = lib.recursiveUpdate waylandService {
          description = "Wayland desktop clock and calendar";
          # Skip while Noctalia/Caelestia/ML4W/HyDE/MinFlair/Lickintosh owns the screen.
          unitConfig.ConditionPathExists = "!%t/orgm-shell-preview.mode";
          serviceConfig.ExecStart = "${config.users.users.${userName}.home}/.local/bin/orgm-desktop-widgets daemon";
        };
        orgm-wayland-notifications = lib.recursiveUpdate waylandService {
          description = "Wayland desktop notification center and OSD";
          aliases = [ "swaync.service" "orgm-hyprland-notifications.service" "orgm-sway-notifications.service" ];
          serviceConfig = {
            ExecStart = "${pkgs.swaynotificationcenter}/bin/swaync";
            Type = "dbus";
            BusName = "org.freedesktop.Notifications";
          };
        };
      };
      environment.etc."sway/config.d/60-session-browser.conf".text =
        if config.orgm.browser.enable then ''
          set $browser orgm-browser --restore-or-focus
          set $browser_ctl orgm-browser
          set $browser_tabs nop
        '' else ''
          set $browser firefox
        '';
      home-manager.users.${userName} = { lib, ... }:
        let dotfiles = pkgs.callPackage ../orgm/orgm-dot.nix { };
        in {
          xdg.configFile."i3-mimeapps.list".text = ''
            [Default Applications]
            inode/directory=thunar.desktop;
          '';
          home.activation.additionalDesktopDotfiles = lib.mkIf (!(config.orgm.desktopBaseline.enable or false)) (lib.hm.dag.entryAfter [ "orgmDotBootstrap" ] (
            lib.concatMapStringsSep "\n" (profile: ''
              $DRY_RUN_CMD ${dotfiles}/bin/orgm-dot --profile ${profile} bootstrap
            '') (lib.remove profileName [ "hyprland" "sway" ])
          ));
        };
    })
    {
      specialisation.server.configuration = {
        orgm.multiDesktop.enable = lib.mkForce false;
        programs.sway.enable = lib.mkForce false;
        programs.hyprland.enable = lib.mkForce false;
        programs.steam.gamescopeSession.enable = lib.mkForce false;
      };
    }
  ];
}
