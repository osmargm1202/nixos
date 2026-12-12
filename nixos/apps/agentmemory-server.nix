# Servidor de la memoria unificada (agentmemory) — corre en macbook13 con Podman rootless.
#
#   - Contenedor `agentmemory` (imagen fijada) con los datos en el volumen `agentmemory-data`.
#     Escucha solo en 127.0.0.1; la tailnet lo alcanza por HTTPS con `tailscale serve`:
#       https://macbook13.tailb870fa.ts.net:8443  (REST + MCP)   y   :10000  (visor).
#   - El secreto (bearer) viene de sops: secrets/shared/agentmemory.yaml → /run/secrets/agentmemory_secret.
#   - Backup diario del export lógico, copiado a orgm-server (~/backups/agentmemory/macbook13/).
#
# Operación y restauración: nixos/hosts/macbook13/README.md, sección "Memoria unificada".
{
  config,
  lib,
  pkgs,
  userName,
  ...
}:
let
  cfg = config.orgm.agentmemory.server;
  home = "/home/${userName}";
  image = "docker.io/ghumarerohit/agentmemory:${cfg.version}";
  secretPath = "/run/secrets/agentmemory_secret";

  ensure = pkgs.writeShellScript "agentmemory-ensure" ''
    set -euo pipefail
    # Usa el podman del sistema (el mismo que los demás contenedores de este host).
    export PATH=/run/wrappers/bin:/run/current-system/sw/bin:${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep ]}
    # Reutiliza el contenedor si ya corre con esta imagen; si no, lo recrea (el volumen se conserva).
    want="${image}"
    have="$(podman inspect agentmemory --format '{{.ImageName}}' 2>/dev/null || true)"
    if [ "$have" = "$want" ] && [ "$(podman inspect agentmemory --format '{{.State.Running}}')" = true ]; then
      exit 0
    fi
    podman pull -q "$want" >/dev/null
    AGENTMEMORY_SECRET="$(cat ${secretPath})" exec podman run -d --replace --name agentmemory \
      --restart unless-stopped \
      -p 127.0.0.1:${toString cfg.apiPort}:3111 -p 127.0.0.1:${toString cfg.viewerPort}:3113 \
      -v agentmemory-data:/data \
      -e AGENTMEMORY_SECRET \
      -e EMBEDDING_PROVIDER=local \
      "$want"
  '';

  backup = pkgs.writeShellScript "agentmemory-backup" ''
    set -euo pipefail
    umask 077
    export PATH=/run/wrappers/bin:${
      lib.makeBinPath [ pkgs.coreutils pkgs.curl pkgs.gzip pkgs.python3 pkgs.openssh pkgs.rsync pkgs.findutils ]
    }
    dir=${home}/backups/agentmemory
    mkdir -p "$dir"
    ts="$(date -u +%Y%m%dT%H%M%SZ)"
    tmp="$(mktemp -d "$dir/.work.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT
    printf 'Authorization: Bearer %s\n' "$(cat ${secretPath})" > "$tmp/hdr"
    curl -fsS -m 600 -H @"$tmp/hdr" http://127.0.0.1:${toString cfg.apiPort}/agentmemory/export -o "$tmp/export.json"
    # El export solo sirve de respaldo si es completo (sin paginación) y tiene la forma esperada.
    python3 - "$tmp/export.json" <<'PY'
    import json, sys
    d = json.load(open(sys.argv[1]))
    ok = (isinstance(d.get("version"), str) and isinstance(d.get("exportedAt"), str)
          and isinstance(d.get("sessions"), list) and isinstance(d.get("memories"), list)
          and isinstance(d.get("summaries"), list) and isinstance(d.get("observations"), dict))
    if not ok:
        sys.exit("export con forma inesperada")
    if d.get("pagination") is not None or d.get("collectionPagination") is not None:
        sys.exit("el export salió paginado: el respaldo estaría incompleto")
    print(f"export válido: {len(d['memories'])} memorias, {len(d['sessions'])} sesiones")
    PY
    out="$dir/agentmemory-$ts.json.gz"
    gzip -9 -c "$tmp/export.json" > "$out"
    gzip -t "$out"
    (cd "$dir" && sha256sum "$(basename "$out")" > "$(basename "$out").sha256")
    # Copia a orgm-server y verificación del hash allí.
    remote=${cfg.backup.user}@${cfg.backup.host}
    rdir=${cfg.backup.remoteDir}
    ssh -o BatchMode=yes -o ConnectTimeout=15 "$remote" "mkdir -p '$rdir'"
    rsync -a --partial -e "ssh -o BatchMode=yes" "$out" "$out.sha256" "$remote:$rdir/"
    ssh -o BatchMode=yes "$remote" "cd '$rdir' && sha256sum -c '$(basename "$out").sha256'"
    # Retención: 14 locales y 90 días en orgm.
    ls -1t "$dir"/agentmemory-*.json.gz 2>/dev/null | tail -n +15 | while read -r f; do rm -f "$f" "$f.sha256"; done
    ssh -o BatchMode=yes "$remote" "find '$rdir' -name 'agentmemory-*' -mtime +90 -delete"
    echo "backup ok: $(basename "$out")"
  '';
in
{
  options.orgm.agentmemory.server = {
    enable = lib.mkEnableOption "the unified-memory server (agentmemory) in a rootless Podman container";
    version = lib.mkOption {
      type = lib.types.str;
      default = "0.9.35";
      description = "Image tag of ghumarerohit/agentmemory (pinned; upgrade deliberately and back up first).";
    };
    apiPort = lib.mkOption { type = lib.types.port; default = 3111; };
    viewerPort = lib.mkOption { type = lib.types.port; default = 3113; };
    httpsPort = lib.mkOption { type = lib.types.port; default = 8443; description = "Tailscale HTTPS port for the REST/MCP API."; };
    backup = {
      host = lib.mkOption { type = lib.types.str; default = "server.or-gm.com"; description = "orgm-server."; };
      user = lib.mkOption { type = lib.types.str; default = userName; };
      remoteDir = lib.mkOption { type = lib.types.str; default = "/home/${userName}/backups/agentmemory/macbook13"; };
      time = lib.mkOption { type = lib.types.str; default = "03:30"; description = "Daily time (server local time)."; };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = builtins.pathExists ../../secrets/shared/agentmemory.yaml;
      message = "agentmemory server needs secrets/shared/agentmemory.yaml (sops).";
    }];

    # Contenedor: unidad de usuario (linger ya activo en macbook13).
    systemd.user.services.agentmemory = {
      description = "agentmemory (memoria unificada) en Podman";
      wantedBy = [ "default.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = ensure;
        TimeoutStartSec = "10min";
      };
    };

    # HTTPS en la tailnet (certificado de Tailscale para macbook13.<tailnet>.ts.net).
    systemd.services.agentmemory-tailscale-serve = {
      description = "Publica agentmemory por HTTPS en la tailnet";
      wantedBy = [ "multi-user.target" ];
      after = [ "tailscaled.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = [
          "${config.services.tailscale.package}/bin/tailscale serve --bg --https=${toString cfg.httpsPort} http://127.0.0.1:${toString cfg.apiPort}"
          "${config.services.tailscale.package}/bin/tailscale serve --bg --https=10000 http://127.0.0.1:${toString cfg.viewerPort}"
        ];
      };
    };

    # Backup diario del export lógico → ~/backups/agentmemory (local) y orgm-server.
    systemd.user.services.agentmemory-backup = {
      description = "Backup diario de la memoria unificada hacia orgm-server";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = backup;
        TimeoutStartSec = "30min";
      };
    };
    systemd.user.timers.agentmemory-backup = {
      description = "Backup diario de agentmemory";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* ${cfg.backup.time}:00";
        Persistent = true;
        RandomizedDelaySec = "10min";
      };
    };
  };
}
