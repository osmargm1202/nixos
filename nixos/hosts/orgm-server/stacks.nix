# Compose stacks that keep running as containers (no usable native module).
# Compose files live in server/stacks/; data, env files and secrets live on the host.
{ config, ... }:
let
  held = config.orgm.server.bootstrap;
  stack = file: { inherit file held; };
in
{
  imports = [ ../../apps/orgm-stacks.nix ];

  orgm.stacks = {
    immich = stack ../../../server/stacks/immich.yaml // { workDir = "/home/osmarg/immich-app"; };
    romm = stack ../../../server/stacks/romm.yaml;
    webodm = stack ../../../server/stacks/webodm.yaml;
    dagendang = stack ../../../server/stacks/dagendang.yaml // { workDir = "/home/osmarg/Code/dagendang-platform"; };
    msg-orgm = stack ../../../server/stacks/msg-orgm.yaml;
    analisis-edes = stack ../../../server/stacks/analisis-edes.yaml;
    orgm-lp = stack ../../../server/stacks/orgm-lp.yaml;
    orgmdns = stack ../../../server/stacks/orgmdns.yaml;
    orgmserver = stack ../../../server/stacks/orgmserver.yaml;
  };
}
