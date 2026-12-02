# Native NixOS services that replace Docker containers on the old host.
# Versions were checked against what ran in the containers: Jellyfin 10.11.11
# and Pi-hole FTL 6.7.1 (databases are not downgraded).
{ config, lib, pkgs, userName, ... }:
let
  home = "/home/${userName}";
  hold = lib.mkIf config.orgm.server.bootstrap (lib.mkForce [ ]);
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
  services.pihole-ftl = {
    enable = true;
    openFirewallDNS = false; # LAN rule in default.nix
    settings.dns.listeningMode = "ALL";
    settings.webserver.port = "8086";
  };
  services.pihole-web = {
    enable = true;
    ports = [ 8086 ];
  };
  systemd.services.pihole-ftl.wantedBy = hold;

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
          listen = [ { addr = "0.0.0.0"; port = 80; } ];
          locations."/".proxyPass = "http://127.0.0.1:8384";
        };
      };
  };
}
