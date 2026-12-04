# Services moved from the old orgm server: ORGM Admin (flake: services.orgm-admin) and
# Vaultwarden, published through their own Cloudflare Tunnel `lenovo` (remote ingress:
# vw.or-gm.com, admin-api.or-gm.com, admin-s3.or-gm.com). The private admin panel
# (adm.or-gm.com) is only reachable from Tailscale.
{ config, inputs, lib, userName, ... }:
let
  secrets = ../../../secrets/shared;
  tailnet = [ "100.64.0.0/10" "fd7a:115c:a1e0::/48" "127.0.0.1" "::1" ];
  acl = lib.concatMapStrings (c: "allow ${c};\n") tailnet + "deny all;";
  adminPort = 8015;
  minioPort = 9000;
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.orgm-admin.nixosModules.default
    ../../apps/cloudflared-token.nix
  ];

  # MinIO 2025-10-15 is flagged insecure in nixpkgs 26.05 (abandoned upstream). Accepted
  # only with these mitigations: loopback bind, no console, only GET/HEAD of the public
  # bucket leaves the host (admin-s3 vhost below), panel limited to Tailscale.
  nixpkgs.config.permittedInsecurePackages = [ "minio-2025-10-15T17-29-55Z" ];

  sops.age.keyFile = lib.mkDefault "/home/${userName}/.config/sops/age/keys.txt";
  sops.secrets = {
    "orgm-admin-postgres-password" = { sopsFile = "${secrets}/orgm-admin.yaml"; key = "postgres-password"; };
    "orgm-admin-jwt-secret" = { sopsFile = "${secrets}/orgm-admin.yaml"; key = "jwt-secret"; };
    "orgm-admin-minio-root" = { sopsFile = "${secrets}/orgm-admin.yaml"; key = "minio-root"; };
    "cloudflared-lenovo-token" = { sopsFile = "${secrets}/cloudflared-lenovo.yaml"; key = "token"; };
  };

  services.orgm-admin = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = adminPort;
    publicUrl = "https://adm.or-gm.com";
    s3.publicUrl = "https://adm.or-gm.com/s3/orgm-public";
    # Same as production on the old host (access is limited by the Tailscale-only vhost).
    auth.enable = false;
    auth.jwtSecretFile = config.sops.secrets."orgm-admin-jwt-secret".path;
    environment.APP_ENV = "production";
    postgres.passwordFile = config.sops.secrets."orgm-admin-postgres-password".path;
    minio.rootCredentialsFile = config.sops.secrets."orgm-admin-minio-root".path;
    # Data comes from the old server (see docs/orgm-server-cutover.md); no seeding.
    postgres.restore = { dump = "/var/lib/orgm-admin-import/postgres.sql"; format = "pg_dumpall"; };
    minio.seedAssets = null;
  };

  orgm.vaultwarden.port = 8222;

  orgm.cloudflared = {
    enable = true;
    tokenFile = config.sops.secrets."cloudflared-lenovo-token".path;
  };

  # Certificate for the private panel, DNS-01 through the existing Cloudflare token.
  security.acme.certs."adm.or-gm.com" = {
    dnsProvider = "cloudflare";
    environmentFile = config.sops.templates."orgm-agents-acme.env".path;
    group = "nginx";
  };

  services.nginx.virtualHosts = {
    "adm.or-gm.com" = {
      useACMEHost = "adm.or-gm.com";
      forceSSL = true;
      extraConfig = ''
        client_max_body_size 50m;
        ${acl}
      '';
      locations."= /mcp" = {
        proxyPass = "http://127.0.0.1:${toString adminPort}";
        extraConfig = "proxy_buffering off; proxy_request_buffering off; proxy_read_timeout 600s;";
      };
      locations."/s3/" = {
        proxyPass = "http://127.0.0.1:${toString minioPort}/";
        extraConfig = "proxy_set_header Host $proxy_host;";
      };
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString adminPort}";
        extraConfig = "proxy_read_timeout 300s;";
      };
    };

    # Origin of the Cloudflare route admin-s3.or-gm.com: public bucket, read only.
    "admin-s3-public" = {
      listen = [ { addr = "127.0.0.1"; port = 8083; } ];
      locations."/orgm-public/" = {
        proxyPass = "http://127.0.0.1:${toString minioPort}";
        extraConfig = ''
          limit_except GET HEAD { deny all; }
          proxy_set_header Host $proxy_host;
        '';
      };
      locations."/".return = "404";
    };
  };
}
