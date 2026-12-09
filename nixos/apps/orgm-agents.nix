{
  config,
  inputs,
  lib,
  userName,
  ...
}:
# ORGM agent hub (Codeman) — shared parameters. Every server is its own hub, with its
# own domain, cases, conversations and routines, and only its own sessions
# (~/Code/amux/PLAN.md §7):
#   services.orgm-agents = { enable = true; dns.manage = true; domain = "orgm.or-gm.com";
#     description = "Para qué es este servidor"; };
# No login in front of Codeman: the hub answers only over Tailscale (tailnetOnly), so who
# gets in is decided by who reaches the tailnet or ssh. A host that turns on app-login for
# its other apps gets its login page at login-<host>.or-gm.com (orgm.appLogin.name, the
# machine's name: login-lenovo, login-macbook13, login-orgm...). Hub domains by host
# (docs/hosts-roles.md): lenovo dis, macbook13 orgm, orgm (orgm-server) orgm-server,
# slci slci.slci, hpebook zenon, nextcloud nextcloud (all under or-gm.com).
let
  cfg = config.services.orgm-agents;
  login = config.services.app-login;
  # A DNS name points at one Tailscale IP only, so each host has its own login page.
  loginHost = "login-${config.orgm.appLogin.name}.or-gm.com";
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
    # Tailnet only, no password and no login.
    passwordless = true;
    # New sessions: each host's main agent plus claude and pi; the pickers only show the
    # ones installed on that server. Their CLIs are kept current there (through bun or
    # npm, whichever installed it).
    settings.CODEMAN_NEW_SESSION_AGENTS = lib.mkDefault "claude,pi";
    settings.CODEMAN_CLI_AUTO_UPDATE = "1";
    extraDomains = lib.optional login.enable loginHost;
    acme = {
      email = lib.mkDefault "osmargm1202@gmail.com";
      environmentFile = config.sops.templates."orgm-agents-acme.env".path;
    };
    # Same age identity as .sops.yaml (&shared_age): every host holding the
    # shared key can restore every backup.
    backup.ageRecipient = lib.mkDefault "age1hmnr736sfpqqs02j8zgaydm9r8c8cw9f5eek644rwvlygkgknaxqe64kx7";
  };

  services.app-login.loginHost = lib.mkIf cfg.enable (lib.mkDefault loginHost);
  services.nginx.virtualHosts = lib.mkIf (cfg.enable && login.enable) {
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
  };
}
