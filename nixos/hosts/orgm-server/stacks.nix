# Compose stacks that keep running as containers (no usable native module).
# Compose files live in server/stacks/; data, env files and secrets live on the host.
{ config, lib, pkgs, ... }:
let
  held = config.orgm.server.bootstrap;
  # Same MinIO as the Lenovo admin stack (nixpkgs 26.05, flagged insecure: accepted in
  # nixos/hosts/orgm-server/services.nix with loopback bind and a read-only public front).
  minioImage = pkgs.dockerTools.buildLayeredImage {
    name = "dagendang-minio";
    tag = "nix";
    contents = [ pkgs.minio pkgs.minio-client pkgs.cacert pkgs.bashInteractive pkgs.coreutils ];
    config = {
      Entrypoint = [ "/bin/minio" ];
      Cmd = [ "server" "/data" "--console-address" ":9001" ];
      Env = [ "PATH=/bin" "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" ];
      ExposedPorts = { "9000/tcp" = { }; "9001/tcp" = { }; };
      Volumes."/data" = { };
    };
  };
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

  # These stacks run images pulled from our own registry (orgmcr.or-gm.com, served by this
  # same machine behind nginx), so they start after it and retry while the certificate or
  # the registry are still coming up. Images already loaded locally are used as is.
  systemd.services = lib.mkMerge [
    { stack-dagendang.serviceConfig.ExecStartPre = [ "${pkgs.docker}/bin/docker load -i ${minioImage}" ]; }
    (lib.genAttrs (map (n: "stack-${n}") [ "dagendang" "msg-orgm" "analisis-edes" "orgm-lp" ]) (_: {
    after = [ "docker-registry.service" "nginx.service" ];
    wants = [ "docker-registry.service" "nginx.service" ];
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = 60;
    };
  }))
  ];
}
