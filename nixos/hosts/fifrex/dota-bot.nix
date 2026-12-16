# Dota 2 Discord bot, native: Go binary built from the repo's flake input, PostgreSQL on the
# system instance (peer auth over the unix socket) and MinIO as the only container (the
# `minio/minio` image saved locally; nixpkgs marks minio insecure), see stacks.nix.
{ config, lib, pkgs, inputs, ... }:
let
  bot = pkgs.buildGoModule {
    pname = "dota-discord-bot";
    version = "unstable-${inputs.discord-dota.shortRev or "dirty"}";
    src = inputs.discord-dota;
    vendorHash = "sha256-JYpN2MA3jeqe8WqXKIDbvFWrWRN5tD2Db3cKhXI0edo=";
    subPackages = [ "." ];
    env.CGO_ENABLED = "0";
    ldflags = [ "-s" "-w" ];
    doCheck = false; # tests need PostgreSQL; they run on the dev machine
  };
  stateDir = "/var/lib/dota-bot";
in
{
  users.users.dotabot = {
    isSystemUser = true;
    group = "dotabot";
    home = stateDir;
  };
  users.groups.dotabot = { };

  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_16;
    ensureDatabases = [ "dotabot" ];
    ensureUsers = [ { name = "dotabot"; ensureDBOwnership = true; } ];
  };

  sops.secrets."dota-bot-env" = {
    sopsFile = ../../../secrets/shared/fifrex.yaml;
    key = "dota-bot-env";
    owner = "dotabot";
  };

  # The bot reads dota/*.json relative to its working directory and writes data/ and logs/.
  systemd.tmpfiles.rules = [
    "d ${stateDir} 0750 dotabot dotabot -"
    "d ${stateDir}/data 0750 dotabot dotabot -"
    "d ${stateDir}/logs 0750 dotabot dotabot -"
    "L+ ${stateDir}/dota - - - - ${inputs.discord-dota}/dota"
  ];

  systemd.services.dota-discord-bot = {
    description = "Dota 2 Discord bot";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "postgresql.service" "stack-discord-dota.service" ];
    wants = [ "network-online.target" ];
    requires = [ "postgresql.service" ];
    serviceConfig = {
      User = "dotabot";
      Group = "dotabot";
      WorkingDirectory = stateDir;
      EnvironmentFile = config.sops.secrets."dota-bot-env".path;
      ExecStart = "${bot}/bin/dota-discord-bot";
      Restart = "always";
      RestartSec = "10s";
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ReadWritePaths = [ stateDir ];
      NoNewPrivileges = true;
    };
  };
}
