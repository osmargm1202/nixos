# Cloudflare Tunnel managed remotely (ingress rules live in Cloudflare; the host only
# runs the connector with the tunnel token). nixpkgs' services.cloudflared expects a
# credentials file and local ingress, so this small unit runs the connector directly.
#
#   orgm.cloudflared = { enable = true; tokenFile = config.sops.secrets."cloudflared-token".path; };
#
# Only ONE host may run the connector of a given tunnel; moving a tunnel to another
# server = disable it here, enable it there with the same token.
{ config, lib, pkgs, ... }:
let
  cfg = config.orgm.cloudflared;
in
{
  options.orgm.cloudflared = {
    enable = lib.mkEnableOption "Cloudflare Tunnel connector (token mode)";
    tokenFile = lib.mkOption {
      type = lib.types.path;
      description = "File containing only the tunnel token (readable by root).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.cloudflared-tunnel = {
      description = "Cloudflare Tunnel connector";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.cloudflared}/bin/cloudflared tunnel --no-autoupdate run --token-file %d/token";
        LoadCredential = "token:${cfg.tokenFile}";
        DynamicUser = true;
        Restart = "always";
        RestartSec = 5;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
      };
    };
  };
}
