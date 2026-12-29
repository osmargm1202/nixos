# Pi-hole for the LAN (ad/tracker blocking + a shared DNS cache). The router hands out
# this machine's address as DNS; devices keep working if it is down only when the router
# also lists a public secondary DNS, so keep one there.
#
# Reuses the web password hash already kept in sops for orgm-server's Pi-hole
# (FTLCONF_webserver_api_pwhash), so it never enters the Nix store.
{ config, lib, pkgs, ... }:
let
  lan = "wlp2s0"; # macbook13 is Wi-Fi only (BCM4350)
  lanIp = "10.0.0.58"; # DHCP reservation for this MAC in the router
  webPort = 8086; # 80/443 belong to the local nginx
in
{
  services.pihole-ftl = {
    enable = true;
    openFirewallDNS = false; # LAN rule below
    settings = {
      dns = {
        # Answer every interface (LAN + Tailscale), not only localhost.
        listeningMode = "ALL";
        upstreams = [ "1.1.1.1" "1.0.0.1" "8.8.8.8" ];
        cache.size = 10000;
        # Local DNS: names the LAN resolves through Pi-hole itself, no Tailscale needed.
        # Pi-hole answers them even though they do not exist upstream. The web UI listens
        # on webPort; nginx (below) lets http://pihole.lan reach it without the port.
        hosts = [ "${lanIp} pihole.lan" ];
      };
      webserver.port = toString webPort;
    };
    lists = [
      {
        url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
        description = "StevenBlack unified hosts";
      }
    ];
  };
  services.pihole-web = {
    enable = true;
    ports = [ webPort ];
  };

  sops.secrets."pihole-env" = {
    sopsFile = ../../../secrets/shared/orgm-server.yaml;
    key = "pihole-env";
  };
  systemd.services.pihole-ftl.serviceConfig.EnvironmentFile = config.sops.secrets."pihole-env".path;
  # nixpkgs' setup script re-adds the declared lists on every start and exits 1 when they
  # already exist in the persistent gravity.db (gravity itself is refreshed fine).
  systemd.services.pihole-ftl-setup.serviceConfig.SuccessExitStatus = [ 1 ];

  # Pi-hole owns port 53 on every address: switch the resolved stub (127.0.0.53:53) off and
  # let the host resolve straight against public DNS (independent of Pi-hole).
  services.resolved.settings.Resolve = {
    DNSStubListener = "no";
    DNS = [ "1.1.1.1" "8.8.8.8" ];
  };

  # http://pihole.lan -> the Pi-hole web UI, served at / by this Pi-hole version (no /admin; a
  # redirect to /admin/ ends in /login and loops after the password). Plain HTTP, LAN only; the firewall below
  # opens 80 on the Wi-Fi interface and the Tailscale rules are untouched).
  services.nginx.virtualHosts."pihole.lan" = {
    listen = [ { addr = "0.0.0.0"; port = 80; } ];
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString webPort}";
      recommendedProxySettings = true;
    };
  };

  networking.firewall.interfaces.${lan} = {
    allowedTCPPorts = [ 53 80 webPort ];
    allowedUDPPorts = [ 53 ];
  };
}
