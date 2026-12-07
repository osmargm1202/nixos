{
  config,
  inputs,
  lib,
  userName,
  ...
}:
# ORGM agent hub (Codeman) — shared parameters. Every server is its own hub, with its
# own domain, login page, cases, conversations and routines (~/Code/amux/PLAN.md §7):
#   services.orgm-agents = { enable = true; dns.manage = true; domain = "orgm.or-gm.com"; };
# The login page is login.<domain> and app-login knows only this server.
let
  cfg = config.services.orgm-agents;
  # Each hub has its own login page: a DNS name points at one Tailscale IP only.
  loginHost = "login.${cfg.domain}";
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.orgm-amux.nixosModules.default
    ./app-login.nix
  ];

  services.orgm-agents = {
    user = lib.mkDefault userName;
    settings.CODEMAN_USERNAME = lib.mkDefault userName;
    # The domain asks for an emailed code (app-login); Codeman itself has no password, so
    # this machine and ssh tunnels to 127.0.0.1:3000 get in without logging in.
    passwordless = true;
    # Who may use which server comes from app-login, managed from Codeman's Admin button.
    serverAccess.enable = true;
    # The Admin button in Codeman manages who may enter and on which servers. It asks
    # its own user and password: the same ones as the app-login panel (PANEL_PASSWORD).
    environmentFiles = lib.optional (
      config.sops.secrets ? PANEL_PASSWORD
    ) config.sops.templates."orgm-agents-admin.env".path;
    # New sessions: one agent per server (each host sets its own); its CLI is kept
    # current on the server (through bun or npm, whichever installed it).
    settings.CODEMAN_NEW_SESSION_AGENTS = lib.mkDefault "claude";
    settings.CODEMAN_CLI_AUTO_UPDATE = "1";
    extraDomains = [ loginHost ];
    acme = {
      email = lib.mkDefault "osmargm1202@gmail.com";
      environmentFile = config.sops.templates."orgm-agents-acme.env".path;
    };
    # Same age identity as .sops.yaml (&shared_age): every host holding the
    # shared key can restore every backup.
    backup.ageRecipient = lib.mkDefault "age1hmnr736sfpqqs02j8zgaydm9r8c8cw9f5eek644rwvlygkgknaxqe64kx7";
  };

  services.app-login = lib.mkIf cfg.enable {
    enable = true;
    inherit loginHost;
    apps.${cfg.domain} = {
      name = "ORGM Code · ${cfg.serverAccess.localServer}";
      sessionTtlHours = 720;
      # Sessions run on this machine only; who may use it is assigned per email in the panel.
      servers = [ cfg.serverAccess.localServer ];
    };
  };
  services.nginx.virtualHosts = lib.mkIf cfg.enable {
    ${loginHost} = {
      useACMEHost = cfg.domain;
      extraConfig = lib.optionalString cfg.tailnetOnly cfg.tailnetAllow;
    };
  };

  sops = lib.mkIf cfg.enable {
    # System-level sops uses the same shared identity the user profile seeds.
    age.keyFile = lib.mkDefault "/home/${userName}/.config/sops/age/keys.txt";
    secrets.CLOUDFLARE_DNS_API_TOKEN.sopsFile = ../../secrets/shared/cloudflare.yaml;
    templates."orgm-agents-acme.env".content = ''
      CLOUDFLARE_DNS_API_TOKEN=${config.sops.placeholder.CLOUDFLARE_DNS_API_TOKEN}
    '';
    # Read by the user unit codeman.service, so owned by the user.
    templates."orgm-agents-admin.env" = lib.mkIf (config.sops.secrets ? PANEL_PASSWORD) {
      owner = userName;
      content = ''
        CODEMAN_ADMIN_USER=${config.services.app-login.panel.user}
        CODEMAN_ADMIN_PASSWORD=${config.sops.placeholder.PANEL_PASSWORD}
      '';
    };
  };
}
