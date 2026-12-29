# Compose stacks that keep running as containers (no native module or private images).
# Compose files live in server/stacks/fifrex-*.yaml; data and env files stay under /home/aj
# (outside Git). Published ports bind 127.0.0.1: Docker bypasses the host firewall, and the
# only way in from outside is the Cloudflare Tunnel (native cloudflared on this host).
{ config, ... }:
let
  stack = file: extra: { inherit file; owner = "aj"; } // extra;
in
{
  imports = [ ../../apps/orgm-stacks.nix ];

  orgm.stacks = {
    # Dynamic DNS (fifrex.com zone) and public-IP / health monitor, with the Resend digest.
    orgmdns = stack ../../../server/stacks/fifrex-orgmdns.yaml { workDir = "/home/aj/orgmdns"; };
    orgmserver = stack ../../../server/stacks/fifrex-orgmserver.yaml { workDir = "/home/aj/fifrexserver"; };
    # Dota 2 bot's MinIO (the bot and PostgreSQL are native, see dota-bot.nix) and its web.
    discord-dota = stack ../../../server/stacks/fifrex-discord-dota.yaml { workDir = "/home/aj/discord-dota"; };
    discord-dota-web = stack ../../../server/stacks/fifrex-discord-dota-web.yaml { workDir = "/home/aj/discord-dota-web"; };
    # YouTube/Reddit to Discord (osmargm1202/feedhook). Replaces FeedCord; for another Discord
    # channel copy the directory + this compose file with a new name.
    dota-feed = stack ../../../server/stacks/feedhook-dota.yaml { workDir = "/home/osmarg/Code/dota-feed"; owner = "osmarg"; };
  };

  # Resend key for the mail digests, rendered where the compose env_file expects it.
  sops.secrets.RESEND_API_KEY.sopsFile = ../../../secrets/shared/resend.yaml;
  sops.templates."fifrex-resend.env" = {
    content = "RESEND_API_KEY=${config.sops.placeholder.RESEND_API_KEY}\n";
    mode = "0444";
  };
}
