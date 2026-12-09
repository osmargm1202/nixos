{
  config,
  inputs,
  lib,
  userName,
  ...
}:
# app-login: email one-time-code login in front of nginx apps (repo osmargm1202/app-login).
# Shared ORGM parameters; each host sets its own loginHost and apps, e.g.
#   services.app-login = { enable = true; loginHost = "login.or-gm.com"; apps."x.or-gm.com".name = "X"; };
# Owners have fixed access to every app and can't be removed. Each app has its own list of
# allowed emails, managed in its admin panel (https://<app>/_auth/admin), which also asks for the
# panel user and PANEL_PASSWORD (secrets/shared/app-login.yaml).
# Trusted machines (Tailscale IPs below) get in without any login; every other device asks
# for an emailed code and then stays in for 7 days.
# Mail goes through Resend when secrets/shared/resend.yaml (RESEND_API_KEY) exists;
# until then the code is written to the journal (journalctl -u app-login).
let
  cfg = config.services.app-login;
  resendFile = ../../secrets/shared/resend.yaml;
  panelFile = ../../secrets/shared/app-login.yaml;
  hasResend = builtins.pathExists resendFile;
  hasPanel = builtins.pathExists panelFile;
  # Tailscale addresses of the machines that skip the login (`tailscale status`).
  # Add legion and slci-windows here once they join the tailnet.
  trustedDevices = {
    osmar = "100.94.177.77";
    orgm-server = "100.100.134.21";
    lenovo = "100.112.28.88";
    envy = "100.73.102.38";
    x13 = "100.112.66.37";
    macbook13 = "100.116.128.87";
    iphone-15 = "100.73.59.3";
    tab-s6-lite = "100.125.69.28";
    jm-orgm = "100.72.189.87"; # Emilio's desktop
  };
  # Devices that skip the login only on the hosts that opt in with
  # `orgm.appLogin.trustedGroups = [ "<group>" ];`, so they are not trusted by every host.
  deviceGroups = {
    # SLCI server and its apps only (not Lenovo): the HP tablet that runs Zenon.
    slci.hpebook = "100.95.142.65";
  };
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.app-login.nixosModules.default
  ];

  options.orgm.appLogin.name = lib.mkOption {
    type = lib.types.str;
    default = config.networking.hostName;
    defaultText = lib.literalExpression "config.networking.hostName";
    description = ''
      Machine name used for the login page: login-<name>.or-gm.com. It is the Tailscale
      name of the machine (orgm-server's hostName is "orgm-server" but it is `orgm` on the
      tailnet, and login-orgm.or-gm.com already exists for it).
    '';
  };

  options.orgm.appLogin.trustedGroups = lib.mkOption {
    type = lib.types.listOf (lib.types.enum (lib.attrNames deviceGroups));
    default = [ ];
    description = "Extra groups of Tailscale devices that skip the login on this host.";
  };

  config = {

    services.app-login = {
      instance = lib.mkDefault "orgm";
      brand.template = lib.mkDefault "orgm";
      mailFrom = lib.mkDefault "ORGM <acceso@orgm.com.do>";
      owners = lib.mkDefault [ "osmargm1202@gmail.com" ];
      settings = {
        # "Remember this device": 7 days without a new code on this browser.
        SSO_TTL = lib.mkDefault "168h";
      };
      bypassNetworks = [
        "127.0.0.1/32"
        "::1/128"
      ]
      ++ map (ip: "${ip}/32") (
        lib.attrValues trustedDevices
        ++ lib.concatMap (group: lib.attrValues deviceGroups.${group}) config.orgm.appLogin.trustedGroups
      );
      # Temporary panel user; the password lives in sops (PANEL_PASSWORD).
      panel.user = lib.mkIf hasPanel (lib.mkDefault "osmarg");
      environmentFile = lib.mkIf (hasResend || hasPanel) config.sops.templates."app-login.env".path;
    };

    sops = lib.mkIf (cfg.enable && (hasResend || hasPanel)) {
      age.keyFile = lib.mkDefault "/home/${userName}/.config/sops/age/keys.txt";
      secrets.RESEND_API_KEY = lib.mkIf hasResend { sopsFile = resendFile; };
      secrets.PANEL_PASSWORD = lib.mkIf hasPanel { sopsFile = panelFile; };
      templates."app-login.env" = {
        content =
          lib.optionalString hasResend "RESEND_API_KEY=${config.sops.placeholder.RESEND_API_KEY}\n"
          + lib.optionalString hasPanel "PANEL_PASSWORD=${config.sops.placeholder.PANEL_PASSWORD}\n";
        restartUnits = [ "app-login.service" ];
      };
    };
  };
}
