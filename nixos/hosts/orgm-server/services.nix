# Native NixOS services that replace Docker containers on the old host.
# Versions were checked against what ran in the containers: Jellyfin 10.11.11
# and Pi-hole FTL 6.7.1 (databases are not downgraded).
{ config, lib, pkgs, userName, ... }:
let
  home = "/home/${userName}";
  hold = lib.mkIf config.orgm.server.bootstrap (lib.mkForce [ ]);
  tailnetOnly = ''
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    allow 127.0.0.1;
    allow ::1;
    deny all;
  '';
in
{
  # ---- Jellyfin: keeps the container's layout ---------------------------------
  # /config -> dataDir, /cache -> cacheDir, and the library paths the database
  # stores (/media/peliculas, /media/series) are bind-mounted read-only.
  services.jellyfin = {
    enable = true;
    user = userName;
    group = userName;
    dataDir = "${home}/jellyfin/config";
    configDir = "${home}/jellyfin/config/config";
    logDir = "${home}/jellyfin/config/log";
    cacheDir = "${home}/jellyfin/cache";
    openFirewall = false;
  };
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [ intel-media-driver intel-vaapi-driver libva-vdpau-driver ];
  };
  users.users.${userName}.extraGroups = [ "render" "video" ];
  fileSystems."/media/peliculas" = {
    device = "${home}/jellyfin/Peliculas";
    fsType = "none";
    options = [ "bind" "ro" "nofail" ];
  };
  fileSystems."/media/series" = {
    device = "${home}/jellyfin/Series";
    fsType = "none";
    options = [ "bind" "ro" "nofail" ];
  };
  systemd.services.jellyfin = {
    unitConfig.RequiresMountsFor = [ home "/media/peliculas" "/media/series" ];
    wantedBy = hold;
  };

  # Immich is intentionally NOT native: nixpkgs 26.05 marks immich 2.7.5 insecure
  # (CVE-2026-59258/82272, no further 2.x updates). It runs as a pinned official
  # container stack on the existing data in place (see stacks.nix).

  # ---- Pi-hole (replaces the container and the docker socket proxy) ----------
  # Settings mirror the old container's pihole.toml (the old gravity.db had no custom
  # groups, clients or domains: only the StevenBlack list). The web password hash comes
  # from sops as FTLCONF_webserver_api_pwhash so it never enters the Nix store.
  services.pihole-ftl = {
    enable = true;
    openFirewallDNS = false; # LAN rule in default.nix
    settings = {
      dns = {
        listeningMode = "ALL";
        upstreams = [ "8.8.8.8" "8.8.4.4" ];
        hosts = [
          "10.0.0.13 orgm.local"
          "10.0.0.1 router.local"
          "10.0.0.13 pihole.local"
          "10.0.0.13 jellyfin.local"
          "10.0.0.13 torrent.local"
          "10.0.0.13 file.local"
          "10.0.0.13 ai.local"
          "10.0.0.13 n8n.local"
          "10.0.0.13 portainer.local"
          "10.0.0.13 pyload.local"
          "10.0.0.13 nginx.local"
          "10.0.0.13 romm.local"
          "10.0.0.13 vw.local"
          "10.0.0.13 fotos.local"
          "10.0.0.13 hc.local"
        ];
      };
      webserver.port = "8086";
    };
    lists = [
      {
        url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
        description = "StevenBlack unified hosts";
      }
    ];
  };
  sops.secrets."pihole-env" = {
    sopsFile = ../../../secrets/shared/orgm-server.yaml;
    key = "pihole-env";
  };
  systemd.services.pihole-ftl.serviceConfig.EnvironmentFile = config.sops.secrets."pihole-env".path;
  # nixpkgs' setup script re-adds the declared lists on every start and exits 1 when they
  # already exist in the persistent gravity.db (gravity itself is refreshed fine).
  systemd.services.pihole-ftl-setup.serviceConfig.SuccessExitStatus = [ 1 ];
  services.pihole-web = {
    enable = true;
    ports = [ 8086 ];
  };
  systemd.services.pihole-ftl.wantedBy = hold;

  # MinIO (dagendang assets) is flagged insecure in nixpkgs 26.05, like on Lenovo. It is
  # accepted knowingly: bound to loopback, anonymous access limited to GET/HEAD below.
  nixpkgs.config.permittedInsecurePackages = [ "minio-2025-10-15T17-29-55Z" ];

  # The registry is this machine: resolve its public name locally so pulls of
  # orgmcr.or-gm.com/... do not depend on the router hairpinning to the WAN address.
  networking.hosts."127.0.0.1" = [ "orgmcr.or-gm.com" ];

  # ---- OCI registry (images for the custom stacks come from here) ------------
  services.dockerRegistry = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 5000;
    storagePath = "${home}/docker-registry/data";
    enableDelete = true;
    enableGarbageCollect = false;
    extraConfig.auth.htpasswd = {
      realm = "Registry Realm";
      path = "${home}/docker-registry/auth/htpasswd";
    };
  };
  # The module creates a `docker-registry` user whose home is the storage path, and
  # reassigns the directory to it (mode 700) at every activation. The service runs as
  # `${userName}`, so that must not happen.
  users.users.docker-registry.createHome = lib.mkForce false;
  systemd.services.docker-registry = {
    unitConfig.RequiresMountsFor = [ home ];
    serviceConfig = {
      User = lib.mkForce userName;
      Group = lib.mkForce userName;
      DynamicUser = lib.mkForce false;
      StateDirectory = lib.mkForce [ ];
    };
  };

  # ---- Samba (same three shares as before) -----------------------------------
  services.samba = {
    enable = true;
    openFirewall = false;
    settings = {
      global = {
        "server string" = "orgm";
        "hosts allow" = "10.0.0. 192.168.1. 100.64.0.0/10 127.";
        "hosts deny" = "0.0.0.0/0";
        "map to guest" = "never";
      };
      Code = { path = "${home}/Code"; "valid users" = userName; browseable = "yes"; "read only" = "no"; };
      Jellyfin = { path = "${home}/jellyfin"; "valid users" = userName; browseable = "yes"; "read only" = "no"; };
      server = { path = home; "valid users" = userName; browseable = "yes"; "read only" = "no"; };
    };
  };

  # ---- nginx: maps the host names Cloudflare Tunnel sends to local ports -----
  # Replaces Nginx Proxy Manager and /etc/nginx/orgm on Arch. Hostnames that
  # belong to services moved to Lenovo are deliberately absent.
  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    recommendedGzipSettings = true;
    clientMaxBodySize = "2000m";
    virtualHosts =
      let
        proxy = port: {
          listen = [ { addr = "0.0.0.0"; port = 80; } ];
          locations."/" = {
            proxyPass = "http://127.0.0.1:${toString port}";
            proxyWebsockets = true;
          };
        };
      in
      {
        "dagendang" = proxy 3010;
        "adm-dagendang" = proxy 1337;
        "dronemap" = proxy 8000;
        "immich" = proxy 2283;
        "jellyfin" = proxy 8096;
        "or-gm" = proxy 3009;
        "pihole-orgm" = proxy 8086;
        "romm" = proxy 8083;
        "msg-orgm" = proxy 4321;
        "analisis-edes" = proxy 8002;
        "registry" = proxy 5000;
        # Private Syncthing GUI, reachable only through Tailscale.
        "sync.or-gm.com" = {
          useACMEHost = "sync.or-gm.com";
          forceSSL = true;
          extraConfig = tailnetOnly;
          # The Syncthing GUI listens on the Tailscale address only (HM drop-in).
          locations."/".proxyPass = "http://100.100.134.21:8384";
        };

        # Public HTTPS (router forwards 80/443 here): the OCI registry and WebODM.
        "orgmcr.or-gm.com" = {
          useACMEHost = "orgmcr.or-gm.com";
          forceSSL = true;
          extraConfig = "client_max_body_size 0; proxy_request_buffering off; proxy_read_timeout 900s;";
          locations."/".proxyPass = "http://127.0.0.1:5000";
        };
        # WebODM: private, reachable only through Tailscale (DNS points to the tailnet IP).
        "drone.or-gm.com" = {
          useACMEHost = "drone.or-gm.com";
          forceSSL = true;
          extraConfig = tailnetOnly + "client_max_body_size 0; proxy_request_buffering off; proxy_read_timeout 900s;";
          locations."/" = {
            proxyPass = "http://127.0.0.1:8000";
            proxyWebsockets = true;
          };
        };

        # Origin of the tunnel route s3.dagendang.com: assets are public and read-only;
        # uploads go straight to MinIO over the compose network (never through here).
        "dagendang-s3-public" = {
          listen = [ { addr = "127.0.0.1"; port = 9100; } ];
          locations."/" = {
            proxyPass = "http://127.0.0.1:9000";
            # The recommended headers add a second `Host`, and MinIO answers 400
            # to duplicate Host headers (broken images).
            recommendedProxySettings = false;
            extraConfig = ''
              limit_except GET HEAD { deny all; }
              proxy_set_header Host $proxy_host;
            '';
          };
        };

        # Unknown host names get nothing (the old nginx answered 444 / rejected TLS).
        "_" = {
          default = true;
          rejectSSL = true;
          locations."/".return = "444";
        };
      };
  };

  # Certificates by DNS-01 through the scoped Cloudflare token (no dependency on
  # port 80 being reachable from outside).
  security.acme = {
    acceptTerms = true;
    defaults = {
      email = "osmargm1202@gmail.com";
      dnsProvider = "cloudflare";
      environmentFile = config.sops.templates."orgm-server-acme.env".path;
      group = "nginx";
    };
    certs = {
      "orgmcr.or-gm.com" = { };
      "drone.or-gm.com" = { };
      "sync.or-gm.com" = { };
    };
  };
  sops.secrets.CLOUDFLARE_DNS_API_TOKEN.sopsFile = ../../../secrets/shared/cloudflare.yaml;
  sops.templates."orgm-server-acme.env".content = ''
    CLOUDFLARE_DNS_API_TOKEN=${config.sops.placeholder.CLOUDFLARE_DNS_API_TOKEN}
  '';
}
