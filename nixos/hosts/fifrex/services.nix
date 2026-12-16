# Native NixOS services that replace Docker containers on the old Arch host.
# Data keeps the paths it had under /home/aj; only qBittorrent, Uptime Kuma and
# File Browser move to /var/lib (their modules sandbox /home away from the service).
{ config, lib, pkgs, ... }:
let
  ext = "/mnt/storage";
  aj = "aj";
  home = "/home/${aj}";
  # Units that read the external disk wait for it and are restarted by storage-recovery.
  needsDisk = { unitConfig.RequiresMountsFor = [ ext ]; };
in
{
  # ---- Jellyfin (was jellyfin/jellyfin:latest; libraries are under /mnt/storage) ----
  # Layout of the container: /config -> dataDir, /cache -> cacheDir.
  services.jellyfin = {
    enable = true;
    user = aj;
    group = aj;
    dataDir = "${home}/jellyfin/config";
    configDir = "${home}/jellyfin/config/config";
    logDir = "${home}/jellyfin/config/log";
    cacheDir = "${home}/jellyfin/cache";
    openFirewall = false;
  };
  hardware.graphics.enable = true;
  users.users.${aj}.extraGroups = [ "render" "video" ];
  systemd.services.jellyfin = needsDisk // {
    unitConfig.RequiresMountsFor = [ ext home ];
  };

  # ---- qBittorrent (was lscr.io/linuxserver/qbittorrent) ---------------------------
  # Profile in /var/lib/qBittorrent (the module forbids a profile under /home);
  # downloads go to /mnt/storage/Torrent. Web UI 8082 as before.
  services.qbittorrent = {
    enable = true;
    user = aj;
    group = "storage";
    webuiPort = 8082;
    torrentingPort = 6881;
  };
  systemd.services.qbittorrent = needsDisk;

  # ---- Uptime Kuma (was louislam/uptime-kuma:2) -------------------------------------
  services.uptime-kuma = {
    enable = true;
    settings = {
      HOST = "0.0.0.0";
      PORT = "3001";
    };
  };

  # ---- File Browser (was filebrowser/filebrowser:s6, root = the user's home) --------
  services.filebrowser = {
    enable = true;
    user = aj;
    group = aj;
    settings = {
      address = "0.0.0.0";
      port = 8084;
      root = home;
    };
  };

  # ---- Pi-hole (was pihole/pihole; same upstreams and local records) -----------------
  services.pihole-ftl = {
    enable = true;
    openFirewallDNS = false; # LAN rules in default.nix
    settings = {
      dns = {
        listeningMode = "ALL";
        upstreams = [ "8.8.8.8" "8.8.4.4" ];
        hosts = [
          "10.0.0.100 pihole.local"
          "10.0.0.100 torrent.local"
          "10.0.0.100 portainer.local"
          "10.0.0.100 file.local"
          "10.0.0.1 router.local"
          "10.0.0.100 jellyfin.local"
          "10.0.0.100 nginx.local"
          "10.0.0.100 fotos.local"
          "10.0.0.100 fifrex.local"
          "10.0.0.254 router2.local"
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
    sopsFile = ../../../secrets/shared/fifrex.yaml;
    key = "pihole-env";
  };
  systemd.services.pihole-ftl.serviceConfig.EnvironmentFile = config.sops.secrets."pihole-env".path;
  # nixpkgs' setup script exits 1 when the lists already exist in the persistent gravity.db.
  systemd.services.pihole-ftl-setup.serviceConfig.SuccessExitStatus = [ 1 ];
  services.pihole-web = {
    enable = true;
    ports = [ 8086 ];
  };

  # ---- Samba: the WD share (valid user aj, as before) --------------------------------
  services.samba = {
    enable = true;
    openFirewall = false;
    settings = {
      global = {
        workgroup = "WORKGROUP";
        security = "user";
        "map to guest" = "never";
        "server min protocol" = "SMB2";
        "hosts allow" = "10.0.0. 100.64.0.0/10 127.";
        "hosts deny" = "0.0.0.0/0";
      };
      WD = {
        path = ext;
        browseable = "yes";
        writable = "yes";
        "guest ok" = "yes";
        public = "yes";
        "valid users" = aj;
        "force user" = aj;
        "create mask" = "0664";
        "directory mask" = "0775";
      };
    };
  };
  systemd.services.smb = needsDisk;
}
