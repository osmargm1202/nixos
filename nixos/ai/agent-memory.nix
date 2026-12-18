# Memoria unificada (agentmemory) — lado cliente, igual en todos los equipos con "ai".
#
# Los comandos (`agent-memory-setup`, `agent-memory-flush`, `agent-update`) y el texto de reglas
# viajan con los dotfiles (`orgm-dot pull ai-tools`), así también existen fuera de NixOS.
# Este módulo añade lo que sí es del sistema:
#   - el secreto compartido (sops) en /run/secrets/agentmemory_secret, si el host usa sops;
#   - un timer que sube las notas guardadas en el spool mientras el servidor no respondía;
#   - opcional (apagado por defecto): el timer que actualiza los agentes 3 veces al día.
# El servidor vive en macbook13: nixos/apps/agentmemory-server.nix.
{
  config,
  lib,
  pkgs,
  userName,
  ...
}:
let
  cfg = config.orgm.agentMemory;
  secretFile = ../../secrets/shared/agentmemory.yaml;
  hasSops = builtins.elem "sops" config.orgm.user.programs && builtins.pathExists secretFile;
  runtimePath = with pkgs; [
    bash coreutils curl python3 gnugrep gnused gawk findutils procps util-linux tmux nodejs_22 bun
  ];
  # Los comandos viven en ~/.local/bin; la unidad falla en silencio si aún no se instalaron.
  # Se añade runtimePath al final: Environment=PATH pisa el `path` de la unidad y sin bash
  # el script (`#!/usr/bin/env bash`) falla con 127 en NixOS.
  unitPath = "%h/.local/bin:%h/.local/state/nix/profiles/agent-node/bin:%h/.bun/bin:%h/.npm-global/bin:${lib.makeBinPath runtimePath}";
in
{
  options.orgm.agentMemory = {
    updateTimer.enable = lib.mkEnableOption ''
      the timer that runs `agent-update` three times a day (06:00, 13:00, 20:00).
      Off until the owner has used the manual command and approves automation
    '';
    updateTimer.restartSessions = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Also relaunch the tmux panes whose agent changed version, with the same conversation ID.";
    };
  };

  config = lib.mkIf (builtins.elem "ai" config.orgm.user.programs) (lib.mkMerge [
    (lib.mkIf hasSops {
      sops.secrets.agentmemory_secret = {
        sopsFile = secretFile;
        key = "agentmemory_secret";
        owner = userName;
        mode = "0400";
      };
    })

    {
      systemd.user.services.agent-memory-flush = {
        description = "Sube a la memoria unificada las notas pendientes del spool";
        path = runtimePath;
        unitConfig.ConditionPathExists = "%h/.local/bin/agent-memory-flush";
        serviceConfig = {
          Type = "oneshot";
          Environment = "PATH=${unitPath}";
          ExecStart = "%h/.local/bin/agent-memory-flush";
        };
      };
      systemd.user.timers.agent-memory-flush = {
        description = "Reintenta cada 10 minutos las notas pendientes de memoria";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2min";
          OnUnitActiveSec = "10min";
        };
      };
    }

    (lib.mkIf cfg.updateTimer.enable {
      systemd.user.services.agent-update = {
        description = "Actualiza Claude Code, Codex, pi y omp";
        path = runtimePath;
        unitConfig.ConditionPathExists = "%h/.local/bin/agent-update";
        serviceConfig = {
          Type = "oneshot";
          Environment = "PATH=${unitPath}";
          ExecStart =
            "%h/.local/bin/agent-update --quiet"
            + lib.optionalString cfg.updateTimer.restartSessions " --restart-sessions";
          TimeoutStartSec = "30min";
        };
      };
      systemd.user.timers.agent-update = {
        description = "Actualización de agentes 3 veces al día";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = [ "*-*-* 06:00:00" "*-*-* 13:00:00" "*-*-* 20:00:00" ];
          Persistent = true;
          RandomizedDelaySec = "5min";
        };
      };
    })
  ]);
}
