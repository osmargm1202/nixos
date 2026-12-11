{ lib, pkgs, ... }:

let
  # These two versions load on Shell 51, but their published metadata omits it.
  # Reuse the packaged files and keep the Shell's version validation enabled.
  allowShell51 = testedVersion: extension:
    if lib.versions.major pkgs.gnome-shell.version != "51" || extension.version != testedVersion then
      extension
    else
      pkgs.runCommand "${extension.name}-shell51" { nativeBuildInputs = [ pkgs.jq ]; } ''
        mkdir -p "$out"
        cp -rs ${extension}/. "$out/"
        metadata="share/gnome-shell/extensions/${extension.extensionUuid}/metadata.json"
        chmod u+w "$out/$(dirname "$metadata")"
        rm "$out/$metadata"
        jq '."shell-version" |= (. + ["51"] | unique)' "${extension}/$metadata" > "$out/$metadata"
      '';
in
{
  imports = [
    ../sddm/sddm.nix
    ../print/printer.nix
    ./gnome/menus.nix
  ];

  services.xserver.enable = true;
  security.polkit.enable = true;
  services.dbus.enable = true;
  services.gvfs.enable = true;
  nixpkgs.config.permittedInsecurePackages = [ "libsoup-2.74.3" ];
  services.gnome.gnome-keyring.enable = true;
  programs.dconf.enable = true;
  security.pam.services.login.enableGnomeKeyring = true;
  services.power-profiles-daemon.enable = true;

  services.desktopManager.gnome.enable = true;
  services.displayManager.defaultSession = "gnome";

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    # Do not force GDK_BACKEND: GTK picks Wayland under GNOME by itself, and
    # xdg-desktop-portal-gnome refuses to serve dialogs (FileChooser,
    # Notification...) when it is set, which makes Brave cancel every download.
  };

  # Belt and braces: an X11 session started earlier (i3) may leave GDK_BACKEND
  # in the systemd user environment; the GNOME portal must never inherit it.
  systemd.user.services.xdg-desktop-portal-gnome.serviceConfig.UnsetEnvironment = [ "GDK_BACKEND" ];

  xdg.mime = {
    enable = true;
    defaultApplications = {
      "text/plain" = [ "org.gnome.TextEditor.desktop" ];
      "application/pdf" = [ "org.gnome.Evince.desktop" ];
      "image/png" = [ "org.gnome.Loupe.desktop" ];
      "image/jpeg" = [ "org.gnome.Loupe.desktop" ];
      "image/webp" = [ "org.gnome.Loupe.desktop" ];
      "application/zip" = [ "org.gnome.FileRoller.desktop" ];
    };
  };

  environment.systemPackages = with pkgs; [
    # GNOME core apps / integration
    gsettings-desktop-schemas
    nautilus
    gnome-online-accounts-gtk
    gnome-console
    gnome-text-editor
    loupe
    evince
    file-roller
    baobab
    gnome-calculator
    gnome-disk-utility
    gnome-logs
    gnome-system-monitor
    seahorse
    gnome-font-viewer
    gnome-characters
    sushi
    gnome-software
    rofi

    # Tweaks / themes
    gnome-tweaks
    gnome-network-displays
    yaru-remix-theme

    # Stable-ish GNOME extensions
    gnomeExtensions.user-themes
    gnomeExtensions.appindicator
    gnomeExtensions.caffeine
    gnomeExtensions.removable-drive-menu
    gnomeExtensions.system-monitor
    gnomeExtensions.dash-to-dock
    (allowShell51 "13" gnomeExtensions.pip-on-top)
    gnomeExtensions.tiling-shell
    gnomeExtensions.clipboard-indicator
    gnomeExtensions.easy-docker-containers

    # Visual / experimental: first disable if Shell stutters
    gnomeExtensions.blur-my-shell
    (allowShell51 "9" gnomeExtensions.background-logo)
    gnomeExtensions.gnome-40-ui-improvements
    gnomeExtensions.veil
    gnomeExtensions.burn-my-windows
  ];
}
