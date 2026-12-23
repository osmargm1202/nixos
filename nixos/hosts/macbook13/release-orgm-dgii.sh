#!/usr/bin/env bash
# Release the DGII controller and worker through the existing rootless project.
set -euo pipefail
test "$(hostname -s)" = macbook13
cd "${1:-$HOME/Code/orgm-automation}"
repo=$PWD
controller_candidate=${2:-localhost/orgm-automation_dgii-release-controller:latest}
worker_candidate=${3:-localhost/orgm-automation_dgii-release-worker:latest}
export APP_PUBLIC_ORIGIN=https://automation.or-gm.com
export ORGM_STATE_DIR="$repo/data" ORGM_SECRETS_DIR="$repo/data/secrets"
if [[ -s data/controller/app-login-proxy-proof ]]; then
  export APP_LOGIN_PROOF_FILE=/app/data/app-login-proxy-proof
fi
export PUID="$(id -u)" PGID="$(id -g)"
compose=(podman-compose --env-file "$repo/data/config/runtime.env" -p orgm-automation -f compose.yaml -f compose.i3.yaml -f compose.podman.yaml)
controller=localhost/orgm-automation_controller:latest
worker=localhost/orgm-automation_dgii:latest
rollback_tag="localhost/orgm-automation_controller:before-dgii-$(date -u +%Y%m%dT%H%M%SZ)"
check_health() {
  for _ in {1..20}; do
    if curl -fsS --max-time 3 http://127.0.0.1:3080/health >/dev/null; then return; fi
    sleep 1
  done
  return 1
}
rollback() {
  trap - ERR
  echo 'El controlador previo se está restaurando.' >&2
  podman tag "$rollback_tag" "$controller"
  "${compose[@]}" up -d --no-build --no-deps --force-recreate controller
  check_health
}
for image in "$controller_candidate" "$worker_candidate"; do podman image exists "$image"; done
for file in data/secrets/{dgii-agents.json,dgii-signing.p12,dgii-signing-password} data/config/dgii-worker.env; do test -s "$file"; done
umask 077
mkdir -p .local
backup=.local/dgii-pre-release-$(date -u +%Y%m%dT%H%M%SZ).sqlite
sqlite3 -readonly data/controller/automation.sqlite ".backup $backup"
test "$(sqlite3 -readonly "$backup" 'PRAGMA quick_check;')" = ok
if [[ $(sqlite3 -readonly data/controller/automation.sqlite "SELECT COUNT(*) FROM jobs WHERE status='running';") != 0 ]]; then
  echo 'Hay trabajos en ejecución. Espera antes de reemplazar el controlador.' >&2
  exit 3
fi
previous=$(podman inspect orgm-automation_controller_1 --format '{{.Image}}')
podman tag "$previous" "$rollback_tag"
podman tag "$controller_candidate" "$controller"
podman tag "$worker_candidate" "$worker"
trap rollback ERR
"${compose[@]}" -f compose.dgii.yaml up -d --no-build --no-deps --force-recreate controller
check_health
curl -fsS --max-time 5 http://127.0.0.1:3080/dgii.js >/dev/null
trap - ERR
"${compose[@]}" -f compose.dgii.yaml up -d --no-build --no-deps dgii
echo "Versión DGII activada. Copia SQLite: $backup"
