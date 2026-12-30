# Lenovo (`lenovo-server`): estado y continuidad

Leer antes de tocar Lenovo. Es memoria escrita por sesiones, no una inspección
fresca: verificar el estado real (`systemctl --failed`, `docker ps`, Git) antes de
actuar. Sin credenciales aquí.

Despliegue: `sudo nixos-rebuild switch --flake path:/home/osmarg/Hobby/nixos#lenovo-server`
(o `nh os switch -H lenovo-server`). **Siempre desde este repo en Git**, nunca desde
copias sueltas (ver incidente 2026-12-07).

## Reparto de equipos (2026-12-09): Lenovo pasa a diseño

Ver `docs/hosts-roles.md`. Decidido por el dueño, **traspaso HECHO el 2026-12-09**: admin, Vaultwarden, túnel y
ORGM Automation corren en macbook13 y Lenovo ya no los define (sus datos viejos siguen en disco como respaldo:
`/var/lib/orgm-admin`, `/var/lib/vaultwarden`, `~/Code/orgm-automation/data`). La VM Windows/Zenon sigue hasta que
`slc-scada` verifique hpebook y pare `lenovo-windows`.
- Hub Codeman de Lenovo: `dis.or-gm.com` (ya en `server.nix`, sin desplegar; hoy sigue en
  `orgm.or-gm.com`). Login: `login-lenovo.or-gm.com`. `orgm.or-gm.com` pasa a macbook13: el hub de
  Lenovo debe moverse **antes** (si no, dos hosts gestionan el mismo registro DNS).
- A macbook13 (Podman rootless, sin Docker; 2 núcleos, 7.6 GB): `orgm-admin-backend` (+Postgres,
  MinIO), Vaultwarden, túnel `lenovo`, `orgm-automation`, `orgm-nextcloud`, `amux`, `app-login`.
  El código ya está copiado en `macbook13:~/Code` (sin `data/`); el procedimiento y el orden están en
  `../macbook13/README.md` (sección Cutover). El módulo `orgm-admin` es ahora `../../apps/orgm-admin-host.nix`
  (`orgm.adminHost.enable`; al traspasar, quitarlo de `server.nix`).
- Desde osmar a Lenovo: copiados (snapshot) `calc`, `calc-cli`, `calc-cli-1020`, `orgm-aa`, `orgm-apant`,
  `orgm-grd`, `orgm-lux`, `orgm-me440`, `orgm-san`, `orgm-assets`, `scan-planos` en `~/Code`.
- Diseño en Lenovo (por hacer): sin GUI; contenedor Arch + i3 con Blender y CADCraft y la GPU asignada
  (hoy la T500 está en `vfio-pci` para la VM Windows: sólo se libera cuando Zenon salga a hpebook);
  acceso remoto visual; MCP cadcraft, blender y gmail; `orgm-nextcloud` sólo con las carpetas en curso.

## Qué hay en Lenovo (servicios en producción)

| Servicio | Dónde se define | Notas |
|---|---|---|
| Windows 11 + T500 VFIO (zenon / agente RPA SCADA) | `windows-docker.nix` | Docker rootful, unidad `lenovo-windows.service`. Ver abajo. |
| ORGM admin backend (`adm.or-gm.com`, solo Tailscale) | `orgm-admin.nix` + input `orgm-admin` (repo `orgm-admin-backend`, rama `feat/nix-flake-prod`) | FastAPI en 127.0.0.1:8015, Postgres local, MinIO 127.0.0.1:9000. |
| Vaultwarden (`vw.or-gm.com`) | `../../apps/vaultwarden.nix` | puerto 8222, datos en `/var/lib/vaultwarden`. |
| Cloudflare Tunnel `lenovo` | `orgm.cloudflared` en `orgm-admin.nix` | `cloudflared-tunnel.service`; rutas vw y admin-s3 (8083, solo GET/HEAD del bucket público); admin-api existe en el túnel pero no se publica (modo privado). |
| ORGM Automation (`automation.or-gm.com`) | `../../apps/orgm-automation.nix` + input `orgm-automation` | Solo el **proxy** nginx (+ app-login) es Nix; los contenedores (podman-compose rootless) se lanzan a mano tras cada arranque. |
| Agent hub (`code.or-gm.com`) | `../../apps/orgm-agents.nix` | `services.orgm-agents`, DNS gestionado desde aquí. |
| Nextcloud, Syncthing, Tailscale, SSH | `server.nix` | |

## Windows VM (desde 2026-12-07: Docker)

- Unidad de sistema `lenovo-windows.service` → `docker compose` con el compose
  generado (`/etc/orgm/windows-vm-compose.yml`), proyecto y contenedor `lenovo-windows`.
- Imagen **local** `localhost/lenovo-windows-dockur:5.16` (dockur 5.16 + SPICE). La unidad
  nunca la descarga ni la construye. Si falta (p. ej. tras borrar `/var/lib/docker`):
  `podman save localhost/local/dockurr-windows-spice:latest | sudo docker load` y
  `sudo docker tag localhost/local/dockurr-windows-spice:latest localhost/lenovo-windows-dockur:5.16`.
  Si ya no existe en Podman: `docker build` con `../../containers/windows/Containerfile.spice`
  sobre `dockurr/windows:5.16`. **No** subir de versión de dockur sin probar: cambia QEMU/firmware.
- Disco: `~/Apps/windows/windows/data.img` (raw 64G, MAC en `windows.mac`). El preflight
  se niega a arrancar si el disco falta (dockur instalaría Windows de cero), si otro
  proceso lo tiene abierto, si la T500 no está en `vfio-pci` o si falta la imagen.
- Red en modo usuario (`NETWORK=passt`), igual que con Podman: Windows conserva NIC y
  perfil de red. Puertos publicados solo en 127.0.0.1 (8006 web, 3389 RDP, 5901 SPICE):
  Docker salta el firewall de NixOS. RDP/agente se usan por el Tailscale propio de
  Windows (`lenovo-windows`, 100.82.81.79). Consola web: `ssh -L 8006:127.0.0.1:8006 lenovo`.
- **Redes Docker en 10.251.0.0/16** (`bip`, `default-address-pools`, subred del compose
  10.251.10.0/24; Windows recibe 10.251.10.2 por passt). Nunca 172.16/12: la LAN SCADA
  172.18.0.0/24 (VILSERVER1) llega por rutas de Tailscale (tabla 52) y tapaba el puente
  172.18.0.0/16 que Docker crea por defecto: el contenedor quedó sin red y Windows sin
  Tailscale (2026-12-07).
- Si el cliente `compose up` se pierde (reinicio de docker con `live-restore`), la unidad
  se reengancha al contenedor en marcha; Windows no se reinicia (probado 2026-12-07).
- Respaldo: el contenedor rootless antiguo `lenovo-windows` (Podman, parado) y el tar
  `/var/tmp/lenovo-windows-dockur-5.16.tar` siguen ahí; **no** arrancar el de Podman
  con el de Docker activo (mismo disco).
- `/shared` = `/home/osmarg` vía samba de dockur con `force user = root`: lo que Windows
  escriba ahí queda con dueño root.
- Un rebuild no reinicia ni para Windows (`restartIfChanged = false`, `live-restore`).
  Aplicar cambios del compose: `sudo systemctl restart lenovo-windows` en un momento elegido
  (apagado limpio ≤130 s).
- Operación: `systemctl status lenovo-windows`, `journalctl -u lenovo-windows -f`,
  `docker ps`, `sudo systemctl stop|start lenovo-windows`.
- El supervisor rootless (`windows-autostart.nix`, `windows-vm`, `lenovo-windows-autostart`)
  queda solo para las configuraciones de escritorio (`orgm.lenovo.windowsRuntime = "podman"`,
  valor por defecto) y para Envy. `lenovo-server` fija `"docker"`.

## Historial

### 2026-12-07 — apagón: Windows no arrancó; migración a Docker

Causa en cadena (gen. 241 del 05-12 y 242 del 07-12, ambas con nixpkgs 26.11):
1. El supervisor nuevo exigía `~/Apps/windows/.env` en 0600 (estaba 0644) → bucle cada 15 s.
2. `podman inspect --format '{{json .Id}}'` falla en Podman 6.2.1 (`.ID` sí funciona) → exit 125.
3. El contenedor viejo (creado por podman-compose en 2026-10) muestra `HostConfig.Devices=[]`,
   por lo que `check_stopped_devices` lo habría rechazado igualmente.
4. Arrancado a mano, QEMU falló en `vfio_container_dma_map … -12`: memlock 8 MiB de la sesión SSH.

La VM llevaba encendida desde 2026-10-11, así que el supervisor nuevo nunca se había
probado al arrancar. Arreglo de emergencia: `chmod 600 .env` y arranque manual bajo
`systemd-run --user -p LimitMEMLOCK=infinity`. Arreglo definitivo: `windows-docker.nix`, en producción desde 13:53 (gen. con
`lenovo-windows.service`). En la puesta en marcha aparecieron: `USB=yes` no vale en dockur
5.16 (se copió el entorno exacto del contenedor viejo: `USB=no`, ratón en ARGUMENTS) y el
choque de la red Docker con 172.18.0.0/24 (ver arriba).
Los fallos 2 y 3 siguen en `windows_runtime.py` (afectan a Envy si usa Podman 6).

### 2026-12-05/07 — migración a NixOS 26.11 hecha fuera de Git

Las generaciones 241 y 242 se construyeron desde copias sin Git (`~/nixos-26.11.5DG1QmST`,
`~/nixos-26.11-fix`), no desde este repo; `~/Hobby/nixos` quedó 45 commits atrás con
cambios ajenos sin commitear. Lo que llevaban esas copias quedó integrado en la rama
`lenovo-26.11-docker-vm` (worktree `~/Hobby/nixos-lenovo`):

- nixpkgs/home-manager `26.05 → 26.11`; input `nixpkgs-2605` fijado para Hyprland
  (ABI de plugins) y MinIO (abandonado/eliminado en 26.11).
- `lib/mk-system.nix`: `deviceTree`/`kernelFile` por defecto para kernels fijados antes de 26.11.
- Quitado `boot.initrd.systemd.enable` explícito (por defecto en 26.11), el `/etc/atuin/config.toml`
  vacío, `boot.initrd.verbose` de thinkpad11e; `systemd.user.extraConfig` y `journald.extraConfig`
  pasan a `settings.*`; extensión GNOME acepta shell 51.
- `orgm-admin.nix` (2026-12-07, tras 502 en adm.or-gm.com): la clave age de sops pasa a
  `/var/lib/sops-nix/key.txt` (con initrd systemd la activación ocurre antes de montar `/home`);
  MinIO se toma del módulo de 26.05 y `orgm-admin-minio-init` crea los buckets.
- Se **conservó** `RequiresMountsFor=/home` de Docker en orgm-server (commit 0cc8c71), que la
  copia había perdido.

### 2026-12-02/04 — admin y Vaultwarden pasan a Lenovo (commits f9c8944, f03932e)

orgm-server (HP EliteDesk) se instaló con nixos-anywhere; el backend ORGM admin, MinIO,
Postgres y Vaultwarden se movieron a Lenovo con su propio túnel Cloudflare.
Restauración inicial desde `/var/lib/orgm-admin-import/postgres.sql` (pg_dumpall).

### 2026-10-30 — ORGM Automation en Lenovo (commit 1d5f175)

Desarrollo y datos movidos de la PC `orgm` a `~/Code/orgm-automation` (continuidad en su
`.local/CONTINUAR-EN-LENOVO.md`). `services.orgm-automation.enable = false`: Nix solo da el
virtual host (Tailscale/loopback, app-login) hacia 127.0.0.1:3080. Los cinco contenedores
(controller, claro, edeeste, tss, backup) se lanzaban a mano con
`podman-compose -f compose.yaml -f compose.i3.yaml -f compose.podman.yaml --profile backups up -d`.

## CloudCLI sustituye a Codeman en Lenovo (2026-12-30)

`dis.or-gm.com` ya sirve **CloudCLI** (`@cloudcli-ai/cloudcli`, fijado en `services.cloudcli.version`), no
Codeman. Módulo: `nixos/apps/cloudcli.nix`; servicio de usuario `cloudcli` en `127.0.0.1:3000`, instalado
desde npm en `~/.local/share/cloudcli` (se reinstala solo al cambiar versión o ABI de node). TLS, nginx solo
Tailscale y DNS siguen viniendo de `services.orgm-agents` (su `port` es el upstream de nginx). Codeman está
apagado (`systemd.user.services.codeman.enable = false`, `attachOnly` off); su estado sigue en `~/.codeman`.
- Desplegar con `nh os switch path:/home/osmarg/Hobby/nixos -H lenovo-server`: `sudo nixos-rebuild` evalúa como
  root y no puede bajar `orgm-amux` (repo privado, sin credenciales de root).
- CloudCLI tiene su propio login: el primer visitante crea la cuenta. Verificar con
  `curl -s https://dis.or-gm.com/api/auth/status` (`needsSetup` debe ser `false`).
- CloudCLI no refleja las ventanas de tmux: lee `~/.claude` y `~/.codex` y reanuda sesiones con su propio
  proceso. No abrir la misma sesión a la vez en tmux y en la web.
- Pendiente: quitar `services.orgm-agents` por completo (mover ACME/nginx/DNS a un módulo propio) y limpiar
  las sesiones `cm-*` de tmux que dejó `codeman-mirror`; probar en SLCI; actualizar `docs/hosts-roles.md`.

## Codeman en modo solo-conectar (2026-12-28)

Codeman (dis.or-gm.com) ya no crea ni revive sesiones: solo muestra las **ventanas de tu tmux
(`main`) que elijas**. Lo que vive, se guarda y se restaura es tu tmux (`tmux-session`).

- `services.orgm-agents.attachOnly = true` pone `CODEMAN_ATTACH_ONLY=1` (parche 0026 de orgm-amux:
  las rutas que crean sesiones responden 403, no hay ofertas de reabrir) y arranca el servicio de
  usuario `codeman-mirror`.
- Elegir una ventana: `prefix + W` en tmux (o `codeman-mirror toggle|on|off`; `codeman-mirror list`).
  Cerrar la pestaña en la web deja de mostrar esa ventana; la ventana no se toca. Cerrar la ventana
  en tmux hace desaparecer la pestaña y no se recrea.
- Cada pestaña es una sesión `cm-<hex>` en tu tmux con un enlace a la ventana (no un grupo de
  sesiones: resurrect lo confundiría con la original). `tmux-session` (merge/attach) y el snapshot
  (`agents.py save`) las ignoran. Las ventanas elegidas se recuerdan por nombre en
  `~/.local/state/codeman-mirror/chosen` (resurrect no guarda opciones de ventana).
- Solo lenovo corre Codeman. En slci se detuvo el `codeman-ta --watch` viejo y se quitó el hook
  `after-new-window`; sus sesiones `-L codeman` y la de nextcloud (`-L codeman-remote`) siguen vivas.
- Queda la sesión propia de Codeman `w1-calc` (`-L codeman`, creada desde la web el 2026-12-25):
  no está en `main`.

## Pendiente

- **ORGM Automation** se volvió a levantar el 2026-12-07 16:17 con `podman-compose` (rootless,
  igual que antes; la base tenía escrituras hasta el apagón, 06-12 21:32). **Sigue sin arranque
  automático**: tras cada reinicio de Lenovo hay que lanzarla a mano desde `~/Code/orgm-automation`
  (comando en el historial 2026-10-30). Pendiente decidir si (a) unidad systemd para
  `podman-compose`, o (b) pasar a Docker (`podman save` → `docker load`, quitar
  `compose.podman.yaml`/`userns_mode: keep-id`, revisar dueños de `data/`) y activar
  `services.orgm-automation.enable`. Respetar su AGENTS.md (no dos ejecutores, no repetir pagos).
- Backups de ORGM Automation fallaban desde 2026-11-12 (`rsync` código 23): un archivo de
  métricas de Chromium (`data/workers/tss/profile/BrowserMetrics/*.pma`) con dueño del subuid
  100000. Borrado con `podman unshare rm`; backup manual local+remoto OK el 2026-12-07. Si
  reaparece, excluir `BrowserMetrics/` en `src/backup.ts` del proyecto.
- `admin-api.or-gm.com` **no** se publica a propósito: orgm-admin corre en modo privado
  (`auth_enabled = false`) y responde 400 «Host no permitido» a todo host que no sea
  `adm.or-gm.com` (lo exige `tests/test_acceso_privado.py`). La ruta del túnel `lenovo` en
  Cloudflare sigue existiendo sin DNS; se puede quitar del panel. `admin-s3.or-gm.com`
  (solo GET/HEAD del bucket público) recibió su CNAME al túnel el 2026-12-07.
- Corregir `.Id`→`.ID` y la comprobación de dispositivos en `../../containers/windows/windows_runtime.py`
  si Envy sigue con Podman.
- `~/Apps/windows/docker-compose.yml` y `windows.sh` (antiguos, fuera del repo) contienen la
  contraseña de Windows en claro.
- Retirar Podman de Lenovo cuando ya no hagan falta las imágenes antiguas.
