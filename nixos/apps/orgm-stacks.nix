# Docker Compose stacks as systemd units, declared per host.
#
# A stack is: a compose file kept in this repository + data and secret files under
# the host (never in Git). To move a stack to another NixOS server, declare the same
# `orgm.stacks.<name>` there, copy its data directory, and place its env file.
#
#   orgm.stacks.romm = { file = ../../server/stacks/romm.yaml; };
#
# The unit runs `docker compose up -d` (containers also keep their own restart
# policy) and `stop` on shutdown. It never removes volumes or runs `down -v`.
{ config, lib, pkgs, userName, ... }:
let
  cfg = config.orgm.stacks;
  home = "/home/${userName}";
in
{
  options.orgm.stacks = lib.mkOption {
    default = { };
    description = "Compose stacks managed as systemd units.";
    type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
      options = {
        enable = lib.mkOption { type = lib.types.bool; default = true; };
        file = lib.mkOption {
          type = lib.types.path;
          description = "Compose file (stored in the repository, without secrets).";
        };
        workDir = lib.mkOption {
          type = lib.types.str;
          default = "${home}/services/${name}";
          description = "Working directory; relative paths and `.env` resolve here.";
        };
        owner = lib.mkOption {
          type = lib.types.str;
          default = userName;
          description = "Owner of the working directory (the account whose data the stack keeps).";
        };
        held = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Do not start automatically (used while restoring data).";
        };
      };
    }));
  };

  config = lib.mkIf (cfg != { }) {
    assertions = [ {
      assertion = config.virtualisation.docker.enable;
      message = "orgm.stacks requires virtualisation.docker.enable";
    } ];

    # Working directories (and `/home/osmarg/services/<name>` for env files) must exist.
    systemd.tmpfiles.rules = lib.mapAttrsToList
      (_: s: "d ${s.workDir} 0750 ${s.owner} ${s.owner} -") (lib.filterAttrs (_: s: s.enable) cfg);

    systemd.services = lib.mapAttrs' (name: s:
      lib.nameValuePair "stack-${name}" (lib.mkIf s.enable {
        description = "Compose stack ${name}";
        wantedBy = lib.mkIf (!s.held) [ "multi-user.target" ];
        after = [ "docker.service" "network-online.target" ];
        wants = [ "network-online.target" ];
        requires = [ "docker.service" ];
        unitConfig.RequiresMountsFor = [ home ];
        path = [ pkgs.docker pkgs.docker-compose ];
        restartTriggers = [ s.file ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          WorkingDirectory = s.workDir;
          ExecStart = "${pkgs.docker-compose}/bin/docker-compose -p ${name} --project-directory ${s.workDir} -f ${s.file} up -d --remove-orphans";
          ExecStop = "${pkgs.docker-compose}/bin/docker-compose -p ${name} --project-directory ${s.workDir} -f ${s.file} stop";
          TimeoutStartSec = 900;
          TimeoutStopSec = 300;
        };
      })) cfg;
  };
}
