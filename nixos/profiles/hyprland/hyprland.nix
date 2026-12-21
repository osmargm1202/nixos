{
  config,
  inputs,
  lib,
  pkgs,
  userName ? "osmarg",
  ...
}:
let
  personalSession = config.orgm.hyprland.personalSession;
  hyprlandInput = if personalSession then inputs.nixpkgs-hyprland else inputs.nixpkgs-2605;
  hyprlandPkgs = hyprlandInput.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  hyprlandPackage = hyprlandPkgs.hyprland;
  hyprlandPortalPackage = hyprlandPkgs.xdg-desktop-portal-hyprland;
  hyprKdeconnectFix = pkgs.callPackage ./hypr-kdeconnect-fix.nix { };
  scrollOverviewPackage = hyprlandPkgs.callPackage ./hyprland-scroll-overview.nix {
    hyprland = hyprlandPackage;
    inherit (hyprlandPkgs.hyprlandPlugins) mkHyprlandPlugin;
  };
  dockPackage = import ./nwg-dock.nix { inherit pkgs inputs; };
  waybarPackage = import ./waybar.nix { inherit pkgs; };
  shellHub = import ./shell-hub.nix { inherit pkgs; };
  multiDesktop = config.orgm.multiDesktop.enable or false;
  desktopBaseline = config.orgm.desktopBaseline.enable or false;
in
{
  imports = [
    ../../sddm/sddm.nix
    ../../print/printer.nix
    ../wallpapers.nix
    ./desktop-session.nix
    { options.orgm.hyprland.personalSession = lib.mkEnableOption "ORGM Hyprland with per-monitor workspaces and Skwd Wall"; }
  ];
  environment.etc."scrolloverview.so" = lib.mkIf (config.programs.hyprland.enable && !desktopBaseline) {
    source = "${scrollOverviewPackage}/lib/libscrolloverview.so";
  };
  # Use the same Quickshell overview on the personal desktops after a renderer
  # crash in the native plugin. Old local plugin builds must also stay unloaded.
  environment.etc."orgm-hyprland/disable-scrolloverview" = lib.mkIf desktopBaseline { text = ""; };
  environment.etc."orgm-hyprland/hyprfocus.so" = lib.mkIf personalSession {
    source = "${hyprlandPkgs.hyprlandPlugins.hyprfocus}/lib/libhyprfocus.so";
  };
  environment.etc."orgm-hyprland/hyprglass.so" = lib.mkIf personalSession {
    source = "${hyprlandPkgs.callPackage ./hyprglass.nix { hyprland = hyprlandPackage; }}/lib/hyprglass.so";
  };
  environment.etc."orgm-hyprland/split-monitor-workspaces" = lib.mkIf personalSession {
    source = pkgs.fetchFromGitHub {
      owner = "zjeffer";
      repo = "split-monitor-workspaces";
      rev = "v0.57.2";
      hash = "sha256-fy4pK/cuzazLOGdHR/597Yvik+2xbO/O6hehWtbd65k=";
    };
  };
  environment.etc."orgm-hyprland/skwd-wall" = lib.mkIf personalSession { text = ""; };
  environment.etc."orgm-hyprland/ml4w" = lib.mkIf personalSession {
    source = import ./ml4w-shell-hub.nix { inherit pkgs; };
  };
  environment.etc."orgm-hyprland/ml4w-qt" = lib.mkIf personalSession {
    source = pkgs.qt6.qt5compat;
  };
  environment.etc."orgm-hyprland/hyde" = lib.mkIf personalSession {
    source = import ./hyde-shell-hub.nix { inherit pkgs; };
  };
  environment.etc."orgm-hyprland/lickintosh" = lib.mkIf personalSession {
    source = import ./lickintosh.nix { inherit pkgs hyprlandPkgs; hyprland = hyprlandPackage; };
  };
  environment.etc."orgm-hyprland/minflair" = lib.mkIf personalSession {
    source = import ./minflair-shell-hub.nix { inherit pkgs; };
  };

  services.xserver.enable = false;
  services.displayManager.defaultSession = "hyprland";

  # The pinned 26.05 compositor runs on glibc 2.42, but 26.11's Mesa (26.3) needs
  # glibc 2.43: Hyprland then cannot dlopen libgallium and aborts at start with
  # "Cannot open backend: no allocator available". Take the system Mesa from the
  # same pin; the newer 26.11 applications load the older Mesa without problems.
  hardware.graphics.package = lib.mkIf (config.programs.hyprland.enable && !personalSession) hyprlandPkgs.mesa;
  hardware.graphics.package32 =
    lib.mkIf (config.programs.hyprland.enable && !personalSession) hyprlandPkgs.pkgsi686Linux.mesa;

  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
    package = hyprlandPackage;
    portalPackage = hyprlandPortalPackage;
  };

  security.polkit = {
    enable = true;
    extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (subject.user == "osmarg" && action.id.indexOf("org.freedesktop.color-manager.") == 0) {
          return polkit.Result.YES;
        }
      });
    '';
  };
  security.pam.services.login.enableGnomeKeyring = true;

  programs.nautilus-open-any-terminal = {
    enable = true;
    terminal = "kitty";
  };

  services.power-profiles-daemon.enable = true;
  services.gnome.gnome-online-accounts.enable = true;

  services.dbus.enable = true;
  nixpkgs.config.permittedInsecurePackages = [ "libsoup-2.74.3" ];
  services.gnome.gnome-keyring.enable = true;
  programs.dconf.enable = true;

  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
      hyprKdeconnectFix
    ];
    config = {
      common.default = [
        "hyprland"
        "gtk"
      ];
      hyprland.default = lib.mkForce [
        "hyprland"
        "gtk"
      ];
      hyprland."org.freedesktop.impl.portal.RemoteDesktop" = "hypr-kdeconnect";
    };
  };

  xdg.terminal-exec = {
    enable = true;
    settings = {
      Hyprland = [ "kitty.desktop" ];
      default = [ "kitty.desktop" ];
    };
  };

  home-manager.users.${userName} =
    { lib, pkgs, ... }@hm:
    let
      mimeAppsDefaults = pkgs.writeText "mimeapps-defaults.list" ''
        [Default Applications]
        inode/directory=org.gnome.Nautilus.desktop
        text/plain=org.gnome.TextEditor.desktop
        text/markdown=org.gnome.TextEditor.desktop
        text/x-markdown=org.gnome.TextEditor.desktop
        text/x-lua=org.gnome.TextEditor.desktop
        text/x-python=org.gnome.TextEditor.desktop
        application/json=org.gnome.TextEditor.desktop
        application/x-shellscript=org.gnome.TextEditor.desktop
        application/pdf=org.gnome.Evince.desktop
        image/png=org.gnome.Loupe.desktop
        image/jpeg=org.gnome.Loupe.desktop
        image/webp=org.gnome.Loupe.desktop
        image/gif=org.gnome.Loupe.desktop
        image/svg+xml=org.gnome.Loupe.desktop
        application/zip=org.gnome.FileRoller.desktop
        application/x-tar=org.gnome.FileRoller.desktop
        application/x-7z-compressed=org.gnome.FileRoller.desktop
        application/x-rar=org.gnome.FileRoller.desktop
      '';
    in
    {
      home.activation.hyprlandShellHub = lib.mkIf (personalSession && !desktopBaseline) (lib.hm.dag.entryAfter [ "orgmDotBootstrap" ] ''
        $DRY_RUN_CMD ${pkgs.python3}/bin/python3 ${./shell-hub-keybinding.py} \
          "${hm.config.xdg.configHome}/hypr" \
          ${../../../dotfiles/config/profiles/hyprland/.config/hypr}
      '');

      dconf.settings = lib.mkIf (builtins.elem config.networking.hostName [ "orgm" "osmar" ]) {
        "org/gnome/desktop/interface" = {
          font-name = "Sans 11";
          text-scaling-factor = 1.0;
        };
      };

      home.activation.mimeAppsDefaults = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        mime_cfg="$HOME/.config/mimeapps.list"
        if [ ! -f "$mime_cfg" ]; then
          $DRY_RUN_CMD mkdir -p "$(dirname "$mime_cfg")"
          $DRY_RUN_CMD cp ${mimeAppsDefaults} "$mime_cfg"
        fi
        $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default org.gnome.Nautilus.desktop inode/directory
      '';
    };

  xdg.mime = {
    enable = true;
    defaultApplications = {
      "inode/directory" = [ "org.gnome.Nautilus.desktop" ];
      "text/plain" = [ "org.gnome.TextEditor.desktop" ];
      "text/markdown" = [ "org.gnome.TextEditor.desktop" ];
      "text/x-markdown" = [ "org.gnome.TextEditor.desktop" ];
      "text/x-lua" = [ "org.gnome.TextEditor.desktop" ];
      "text/x-python" = [ "org.gnome.TextEditor.desktop" ];
      "application/json" = [ "org.gnome.TextEditor.desktop" ];
      "application/x-shellscript" = [ "org.gnome.TextEditor.desktop" ];
      "application/pdf" = [ "org.gnome.Evince.desktop" ];
      "image/png" = [ "org.gnome.Loupe.desktop" ];
      "image/jpeg" = [ "org.gnome.Loupe.desktop" ];
      "image/webp" = [ "org.gnome.Loupe.desktop" ];
      "image/gif" = [ "org.gnome.Loupe.desktop" ];
      "image/svg+xml" = [ "org.gnome.Loupe.desktop" ];
      "application/zip" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-tar" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-7z-compressed" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-rar" = [ "org.gnome.FileRoller.desktop" ];
    };
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    TERMINAL = "kitty";
  } // lib.optionalAttrs (!multiDesktop && config.programs.hyprland.enable) {
    XDG_SESSION_TYPE = "wayland";
    XDG_SESSION_DESKTOP = "Hyprland";
    XDG_CURRENT_DESKTOP = "Hyprland";
    QT_QPA_PLATFORM = "wayland";
    QT_QPA_PLATFORMTHEME = "qt5ct";
    QT_QPA_PLATFORMTHEME_QT6 = "qt6ct";
    GDK_BACKEND = "wayland,x11";
    CLUTTER_BACKEND = "wayland";
  };

  # The TCL Roku TV uses Miracast over Infrastructure Connection
  # Establishment (MICE); it connects to GND's fixed RTSP listener on 7236.
  networking.firewall.allowedTCPPorts = [ 7236 ];

  environment.systemPackages = with pkgs; [
    # Released compositor and matching portal from the selected NixOS channel.
    hyprlandPackage
    xwayland
    hyprpaper
    mpvpaper
    hyprpolkitagent

    # Portal / XDG
    xdg-utils
    desktop-file-utils
    xdg-desktop-portal
    hyprlandPortalPackage
    xdg-desktop-portal-gtk

    # Clipboard / screenshots / wlroots-compatible tools
    cliphist
    grim
    slurp
    swappy
    wl-clipboard
    wl-screenrec
    wtype
    woomer

    # Hardware controls
    brightnessctl
    pamixer
    playerctl
    pavucontrol
    pasystray
    nwg-look

    # GNOME apps used as defaults
    # Uso esporádico via `, app` (nix run): apostrophe, baobab,
    # gnome-disk-utility, gnome-logs, seahorse, gnome-font-viewer,
    # gnome-characters, warehouse, gnome-tweaks, overskride, iwgtk
    nautilus
    totem
    gnome-online-accounts-gtk
    gnome-text-editor
    loupe
    evince
    mpv
    file-roller
    gnome-calculator
    gnome-system-monitor
    sushi
    gnome-software
    gnome-network-displays

    # Desktop integration / theming
    gsettings-desktop-schemas
    adwaita-icon-theme
    hicolor-icon-theme
    gnome-themes-extra
    catppuccin-gtk
    catppuccin-cursors.macchiatoTeal
    catppuccin-cursors.latteTeal
    colloid-icon-theme
    libsForQt5.qtstyleplugin-kvantum
    libsForQt5.qt5ct
    qt5.qtwayland
    kdePackages.qtstyleplugin-kvantum
    qt6Packages.qt6ct
    qt6.qtwayland
    shared-mime-info
    dconf
    glib
    gnome-keyring
    hyprlock
    hypridle
    ((if multiDesktop then lib.hiPrio else lib.id) (rofi.override { plugins = [ rofi-calc ]; }))
    rofimoji
    libqalculate
    bluetui
    blueman
    networkmanagerapplet
    nwg-displays
    dockPackage
    pulsemixer
    (if multiDesktop then lib.hiPrio waybarPackage else waybarPackage)
  ] ++ lib.optionals personalSession [
    shellHub
    inputs.skwd-wall.packages.${pkgs.stdenv.hostPlatform.system}.default
    (import ./caelestia-orgm.nix { inherit pkgs; })
    pkgs.noctalia
    pkgs.matugen
    pkgs.papirus-icon-theme
    pkgs.kora-icon-theme
  ];

  security.pam.services.hyprlock = { };

}
