{ lib, pkgs, userName, ... }:
{
  imports = [
    ./gnome.nix
    ./i3.nix
    ./fingerprint.nix
  ];

  boot.kernelPackages = pkgs.linuxPackages;
  boot.loader.systemd-boot.configurationLimit = 3;
  zramSwap.enable = true;
  services.btrfs.autoScrub.enable = true;
  services.thermald.enable = true;
  programs.steam.gamescopeSession.enable = false;

  # SDDM presents Wayland sessions and the optional i3/X11 session together.
  services.displayManager = {
    defaultSession = lib.mkForce "sway";
    autoLogin.enable = false;
    sddm.settings.Users.RememberLastSession = false;
  };
  orgm.sddm.qylockTheme = "material-you-dark";
  programs.hyprland.enable = true;
  # Use the signed stock Xwayland build; i3's Xorg retains its normal fonts.
  programs.xwayland.package = pkgs.xwayland;
  xdg.portal.config.hyprland.default = [ "hyprland" "gtk" ];
  home-manager.users.${userName} = {
    xdg.configFile."hypr/hyprland.lua".source = pkgs.replaceVars ./hyprland.lua {
      polkitAgent = "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
    };
    xdg.configFile."hypr/hypridle.conf".source =
      ../../../dotfiles/config/profiles/hyprland/.config/hypr/hypridle.conf;
    # The system launcher is already installed. Brave can write a user copy on
    # first run, so Home Manager should leave that path to the browser.
    home.file.".local/share/applications/brave-origin.desktop".enable = false;
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
  };

  orgm.browser = {
    enable = true;
    useForWebapps = false;
  };
  environment.etc."sway/config.d/60-zbook-browser.conf".text = ''
    set $browser orgm-browser --restore-or-focus
    set $browser_ctl orgm-browser
    set $browser_tabs nop
  '';

  # The installer provisions the password privately in the target system.
  users.users.${userName}.initialHashedPassword = "!";
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
  };
  environment.systemPackages = with pkgs; [
    xterm hypridle
    pciutils usbutils smartmontools btrfs-progs mesa-demos libva-utils
    alsa-utils v4l-utils
    # Keep the lightweight desktop utilities available alongside GNOME's.
    mousepad ristretto mupdf thunar mpv
  ];
}
