{ config, lib, pkgs, userName, ... }:
# CloudCLI (siteboon/claudecodeui, npm @cloudcli-ai/cloudcli): web UI for Claude Code and Codex
# sessions, usable from a phone. It replaces Codeman as the hub's backend on a host:
#   services.cloudcli.enable = true;
# It listens on loopback only. TLS, the Tailscale-only allow list and the DNS record come from
# services.orgm-agents (nginx vhost for its domain proxies to this port), so the name keeps
# working from every tailnet device. CloudCLI has its own login: the first visitor creates the
# account, so create it right after the first start.
#
# The package is not in nixpkgs. It is installed from npm into the user's data dir at a pinned
# version, the same way the agent CLIs (claude, codex) are installed; bcrypt, better-sqlite3 and
# node-pty ship binaries for linux-x64, gcc/python are on PATH only as a fallback.
let
  cfg = config.services.cloudcli;
  home = config.users.users.${cfg.user}.home;
  dir = "${home}/.local/share/cloudcli";
  node = pkgs.nodejs_22;
  toolPath = [
    node
    pkgs.gcc
    pkgs.gnumake
    pkgs.python3
    pkgs.git
    pkgs.tmux
  ];
  ensure = pkgs.writeShellScript "cloudcli-ensure" ''
    set -eu
    stamp="${dir}/.stamp"
    want="${cfg.version} node-abi-$(node -p process.versions.modules)"
    if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$want" ] && [ -x "${dir}/node_modules/.bin/cloudcli" ]; then
      exit 0
    fi
    mkdir -p "${dir}"
    npm install --prefix "${dir}" --no-audit --no-fund --loglevel=error \
      "@cloudcli-ai/cloudcli@${cfg.version}"
    printf '%s' "$want" > "$stamp"
  '';
in
{
  options.services.cloudcli = {
    enable = lib.mkEnableOption "CloudCLI, the web UI for Claude Code and Codex sessions";
    user = lib.mkOption {
      type = lib.types.str;
      default = userName;
      description = "User that runs CloudCLI; their agent logins and sessions (~/.claude, ~/.codex) are what it shows.";
    };
    version = lib.mkOption {
      type = lib.types.str;
      default = "1.37.15";
      description = "Pinned @cloudcli-ai/cloudcli version. Changing it reinstalls on the next service start.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = config.services.orgm-agents.port;
      defaultText = lib.literalExpression "config.services.orgm-agents.port";
      description = "Loopback port. Defaults to the hub's nginx upstream port so its vhost reaches CloudCLI.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${cfg.user}.linger = true;

    systemd.user.services.cloudcli = {
      description = "CloudCLI web UI for Claude Code and Codex";
      wantedBy = [ "default.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      unitConfig.ConditionUser = cfg.user;
      environment = {
        HOST = "127.0.0.1";
        PORT = toString cfg.port;
        PATH = lib.mkForce (
          lib.concatStringsSep ":" (
            map (p: "${p}/bin") toolPath
            ++ [
              "${home}/.local/bin"
              "${home}/.bun/bin"
              "${home}/.npm-global/bin"
              "/etc/profiles/per-user/${cfg.user}/bin"
              "/run/current-system/sw/bin"
              "/run/wrappers/bin"
            ]
          )
        );
      };
      serviceConfig = {
        Type = "simple";
        WorkingDirectory = home;
        ExecStartPre = "${ensure}";
        ExecStart = "${dir}/node_modules/.bin/cloudcli --port ${toString cfg.port}";
        TimeoutStartSec = "10min"; # first start installs from npm
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
