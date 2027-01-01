{ config, inputs, lib, pkgs, ... }:
let
  aliases = {
    clockwork = "clockwork/orbital";
    wuthering-waves = "wuwa";
    osu-mania = "osumania";
    ninja-gaiden = "ninja_gaiden";
  };
  selected = config.orgm.sddm.qylockTheme;
  # The native lock-window hotplug patch targets Quickshell 0.3.0.
  lockPkgs = inputs.nixpkgs-2605.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  runtime = pkgs.callPackage ./qylock-runtime.nix {
    quickshell = lockPkgs.quickshell;
    lockQt6 = lockPkgs.qt6;
    # PAM modules load inside this Quickshell process, so they need its glibc.
    # A newer one fails with "Module is unknown" and nobody can unlock.
    pam = lockPkgs.pam;
    defaultTheme = aliases.${selected} or selected;
    fprintd = config.services.fprintd.package;
    fingerprintEnabled = config.orgm.sway.fingerprint.enable;
    manageSddm = config.services.displayManager.sddm.enable;
  };
  # Preserve the compositor integration (and non-Qt settings), then use the
  # pinned Qt dependency closure required by ALL catalog themes.
  greeterBase = config.services.displayManager.sddm.settings.General.GreeterEnvironment or "";
  greeterEnvironment = lib.concatStringsSep "," (
    lib.optional (greeterBase != "") greeterBase
    ++ lib.mapAttrsToList (name: value: "${name}=${value}") runtime.greeterEnvironment
  );
in
{
  options.orgm.sway.fingerprint.enable = lib.mkEnableOption "parallel fingerprint authentication in the private Qylock PAM policy";
  config = lib.mkIf (config.programs.sway.enable || config.programs.hyprland.enable) {
    assertions = [ {
      assertion = !config.orgm.sway.fingerprint.enable || config.services.fprintd.enable;
      message = "Qylock fingerprint authentication requires services.fprintd.enable.";
    } ];
    environment.systemPackages = [ runtime ];
    # HOME launcher prefers this system metadata over the temporary GC root.
    environment.pathsToLink = [ "/share/orgm-qylock" ];
    security.polkit.enable = true;
    environment.etc."sddm.conf.d/90-orgm-qylock.conf" = lib.mkIf config.services.displayManager.sddm.enable { text = ''
      # Managed by orgm-qylock; changes take effect at the next login.
      [Theme]
      Current=current
      ThemeDir=/var/lib/orgm-qylock/sddm
      [General]
      GreeterEnvironment=${greeterEnvironment}
    ''; };
    system.activationScripts.orgmQylock = {
      deps = [ "etc" ];
      text = ''
        # Does not restart SDDM, touch the sensor or change user authentication.
        ${runtime}/bin/orgm-qylock-apply init
      '';
    };
  };
}
