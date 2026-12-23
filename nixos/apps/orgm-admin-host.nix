# ORGM Admin host (flake: services.orgm-admin + Postgres + MinIO) and the Cloudflare
# Tunnel `lenovo` that publishes it together with Vaultwarden (remote ingress:
# vw.or-gm.com, admin-api.or-gm.com, admin-s3.or-gm.com). The private admin panel
# (adm.or-gm.com) is only reachable from Tailscale.
#
# Portable: the host that should run it sets `orgm.adminHost.enable = true`. Only ONE
# host may run the tunnel connector and own the data (Lenovo today; macbook13 after the
# cutover, see nixos/hosts/macbook13/README.md).
{ config, inputs, lib, pkgs, userName, ... }:
let
  cfg = config.orgm.adminHost;
  secrets = ../../secrets/shared;
  tailnet = [ "100.64.0.0/10" "fd7a:115c:a1e0::/48" "127.0.0.1" "::1" ];
  acl = lib.concatMapStrings (c: "allow ${c};\n") tailnet + "deny all;";
  adminPort = 8015;
  minioPort = 9000;
  admin = config.services.orgm-admin;
  minioEndpoint = "http://127.0.0.1:${toString minioPort}";
  minioCredentials = config.sops.secrets."orgm-admin-minio-root".path;
  minioPkgs = import inputs.nixpkgs-2605 {
    system = pkgs.stdenv.hostPlatform.system;
    inherit (config.nixpkgs) config;
  };
  minioDir = "${admin.dataDir}/minio";
  # Reuse the 26.05 unit's permissions, credential reload and service hardening.
  legacyMinio = import (inputs.nixpkgs-2605 + "/nixos/modules/services/web-servers/minio.nix") {
    inherit lib pkgs;
    config = config // {
      services.minio = {
        enable = true;
        package = minioPkgs.minio;
        listenAddress = "127.0.0.1:${toString minioPort}";
        consoleAddress = "127.0.0.1:9001";
        dataDir = [ "${minioDir}/data" ];
        configDir = "${minioDir}/config";
        certificatesDir = "${minioDir}/certs";
        rootCredentialsFile = minioCredentials;
        accessKey = "";
        secretKey = "";
        region = "us-east-1";
        browser = true;
      };
    };
  };
  minioInit = pkgs.writeText "orgm-admin-minio-init.py" ''
    import json
    import os
    import sys
    import time

    import boto3
    from botocore.config import Config
    from botocore.exceptions import ClientError, EndpointConnectionError

    endpoint, private_bucket, public_bucket = sys.argv[1:]
    s3 = boto3.client(
        "s3",
        endpoint_url=endpoint,
        region_name="us-east-1",
        config=Config(connect_timeout=2, read_timeout=5, retries={"total_max_attempts": 1}),
        aws_access_key_id=os.environ["MINIO_ROOT_USER"],
        aws_secret_access_key=os.environ["MINIO_ROOT_PASSWORD"],
    )
    for attempt in range(90):
        try:
            buckets = {bucket["Name"] for bucket in s3.list_buckets()["Buckets"]}
            break
        except EndpointConnectionError:
            if attempt == 89:
                raise
            time.sleep(2)

    for bucket in {private_bucket, public_bucket} - buckets:
        try:
            s3.create_bucket(Bucket=bucket)
        except ClientError as error:
            if error.response["Error"]["Code"] != "BucketAlreadyOwnedByYou":
                raise

    try:
        s3.get_bucket_policy(Bucket=public_bucket)
    except ClientError as error:
        if error.response["Error"]["Code"] != "NoSuchBucketPolicy":
            raise
        s3.put_bucket_policy(
            Bucket=public_bucket,
            Policy=json.dumps({
                "Version": "2012-10-17",
                "Statement": [{
                    "Effect": "Allow",
                    "Principal": "*",
                    "Action": "s3:GetObject",
                    "Resource": f"arn:aws:s3:::{public_bucket}/*",
                }],
            }),
        )
  '';
  minioInitPython = pkgs.python3.withPackages (python: [ python.boto3 ]);
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.orgm-admin.nixosModules.default
    ./cloudflared-token.nix
  ];

  options.orgm.adminHost.enable = lib.mkEnableOption "ORGM Admin backend, Postgres, MinIO and the Cloudflare tunnel";

  config = lib.mkIf cfg.enable (lib.mkMerge [
  legacyMinio.config
  {
  # MinIO 2025-10-15 is flagged insecure in nixpkgs 26.05 (abandoned upstream). Accepted
  # only with these mitigations: loopback bind, no console, only GET/HEAD of the public
  # bucket leaves the host (admin-s3 vhost below), panel limited to Tailscale.
  nixpkgs.config.permittedInsecurePackages = [ "minio-2025-10-15T17-29-55Z" ];

  # System sops decrypts during activation, which with the systemd initrd runs BEFORE
  # /home (separate partition) is mounted: with the key under /home no secret was
  # installed after a reboot and orgm-admin / MinIO / Postgres init failed (502 on
  # adm.or-gm.com, 2026-12-07). The same age identity is kept on the root disk.
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";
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
    # The existing MinIO unit supplies local S3 independently of the backend.
    s3.endpointUrl = minioEndpoint;
    minio.enable = false;
    minio.rootCredentialsFile = minioCredentials;
    # Data comes from the old server (see docs/orgm-server-cutover.md).
    postgres.restore = { dump = "/var/lib/orgm-admin-import/postgres.sql"; format = "pg_dumpall"; };
    minio.seedAssets = null;
  };

  systemd.tmpfiles.rules = [ "d ${minioDir} 0755 root root - -" ];
  systemd.services = {
    orgm-admin = {
      requires = [ "orgm-admin-minio-init.service" ];
      after = [ "orgm-admin-minio-init.service" ];
    };
    orgm-admin-minio-init = {
      description = "ORGM admin: initialize local S3 buckets";
      requires = [ "minio.service" ];
      after = [ "minio.service" ];
      serviceConfig = {
        Type = "oneshot";
        TimeoutStartSec = "6min";
        RemainAfterExit = true;
        DynamicUser = true;
        EnvironmentFile = minioCredentials;
        ExecStart = lib.escapeShellArgs [
          "${minioInitPython}/bin/python3"
          minioInit
          minioEndpoint
          admin.s3.bucket
          admin.s3.publicBucket
        ];
        NoNewPrivileges = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectHome = true;
        ProtectSystem = "strict";
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        CapabilityBoundingSet = "";
      };
    };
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

  services.app-login.apps = lib.mkIf config.services.app-login.enable {
    "adm.or-gm.com" = {
      name = "ORGM Admin";
      sessionTtlHours = 168;
    };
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
  ]);
}
