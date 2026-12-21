# Reparto de equipos (2026-12-09)

> **2026-12-21:** el único hub de agentes (Codeman) es **lenovo** (`dis.or-gm.com`), y el único desarrollo activo
> de Codeman (`orgm-amux`) vive en `~/Code/amux` de lenovo. Los demás equipos usan Claude y Codex directamente
> en tmux; no se mantienen copias de `amux` en otros equipos.

Fuente de verdad del reparto de responsabilidades entre equipos. Cada equipo trabaja en su
plataforma y solo en lo suyo; cada servidor es su propio hub de agentes (Codeman,
`services.orgm-agents`) con su dominio, y los agentes de cada equipo viven en tmux
(accesibles por SSH). No es autorización operativa: verificar el estado real antes de actuar.

| Equipo (Tailscale) | Rol | Hub (Codeman) | Login (app-login) |
|---|---|---|---|
| `lenovo` (config `lenovo-server`) | Diseño: cálculo, planos, Blender/CADCraft | `dis.or-gm.com` | `login-lenovo.or-gm.com` |
| `macbook13` | Automatizaciones y procesos administrativos | — (Codeman apagado 2026-12-21; el módulo sigue para el login y los certificados) | `login-macbook13.or-gm.com` |
| `orgm` (config `orgm-server`, HP EliteDesk) | Servidor y backups | — (apagado 2026-12-21) | `login-orgm.or-gm.com` (ya existe) |
| `slci` (VPS, fuera de este repo) | Plataforma y procesos de SLCI y sus clientes | `slci.slci.or-gm.com` (+ `slci.slci.stream`) — apagado 2026-12-21 (servicio `codeman` y su backup desactivados; el proxy y los archivos siguen) | `login-slci.or-gm.com` (en curso, ver abajo) |
| `hpebook` (tablet Windows 11) | Automatización Zenon y procesos SLCI | sin hub: acceso por SSH y RDP | — |
| `fifrex` (config `fifrex`, HP EliteBook 8570p) | Servidor de casa: multimedia, DNS, bot de Dota, Samba | — (sin hub; solo Claude y Codex) | — |
| `nextcloud` | Plataforma de la nube (acceso a archivos) | `nextcloud.or-gm.com` (Apache como proxy, solo tailnet) — apagado 2026-12-21 (servicio `codeman` y su backup desactivados; el proxy y los archivos siguen) | `login-nextcloud.or-gm.com` (sin usar) |
| `x13`, `osmar`, `envy` | Accesos personales del dueño; entran a todo sin login | — | — |

Regla del login: siempre `login-<equipo>.or-gm.com`, con `<equipo>` = nombre del equipo en Tailscale
(`lenovo`, `macbook13`, `orgm`, `slci`, `hpebook`, `nextcloud`); es independiente del dominio del hub.
`login-orgm.or-gm.com` ya existía apuntando al HP. Lo calcula `nixos/apps/orgm-agents.nix` con la opción
`orgm.appLogin.name` (por defecto el hostName). El login solo existe en los equipos que protegen otras apps
con app-login (hoy: Lenovo `automation.or-gm.com` → pasa a macbook13).

## Qué hace cada equipo

**macbook13 — automatizaciones y administración.** Recibe de Lenovo: `orgm-admin-backend`
(+ Postgres 17 + MinIO), Vaultwarden, el túnel Cloudflare `lenovo`, el proxy y los contenedores de
`orgm-automation`, y el nuevo `orgm-nextcloud` (contenedor Arch+i3 con el cliente de sincronización;
su Postgres vive aquí). Proyectos de `~/Code`: `amux`, `app-login`, `orgm-admin-backend`,
`orgm-automation`, `orgm-nextcloud`. Detalle y procedimiento de traspaso:
`nixos/hosts/macbook13/README.md`.

**lenovo — diseño.** Sin interfaz gráfica. Recibe de `osmar` los proyectos de `~/Code` de cálculo
(`calc*`, `orgm-*` de ingeniería, `SLC`, `slc-sel-5030`, `hvac-ep200`, etc.). Blender y CADCraft
corren en un contenedor Arch + i3 con la GPU pasada al contenedor (acceso visual por escritorio
remoto desde envy/osmar/x13). MCP de CADCraft, Blender y Gmail para diseño. Una instancia de
`orgm-nextcloud` baja solo las carpetas de los proyectos en curso. Deja de alojar admin,
Vaultwarden, túnel y automatización (van a macbook13) y la VM Windows/Zenon (va a hpebook).

**orgm (orgm-server) — servidor y backups.** Sin cambios de rol: Immich, Jellyfin, ROMM, registry,
Pi-hole, webodm, backups (Postgres de macbook13 → `~/backups/orgm-admin/macbook13/postgresql/`).

**slci — SLCI.** Plataforma y procesos de SLCI y de los clientes de SLCI.

**hpebook — Zenon.** Reemplaza a la VM Windows de Lenovo para el agente RPA del SCADA Zenon
y los procesos SLCI. Windows 11 Pro; sin tmux, el agente se maneja por SSH/PowerShell.

**nextcloud — nube.** Sin cambios de rol; hoy el SSH de `osmarg` está denegado por la política de
Tailscale (hay que permitirlo en la consola de administración de Tailscale).

## Estado y pendientes del reparto (2026-12-10)

- **Hecho:** hubs `dis.or-gm.com` (lenovo), `orgm.or-gm.com` (macbook13), `orgm-server.or-gm.com`, `slci.slci.or-gm.com`
  y `nextcloud.or-gm.com`. Traspaso Lenovo → macbook13 completo (admin, Vaultwarden, túnel, automation). Proyectos de
  `~/Code` de osmar en Lenovo; sesiones reubicadas (osmar → Lenovo, Lenovo → macbook13). Logins de Claude y gh hechos.
  Tamaño de ventana tmux de Codeman: `window-size latest` (manda el cliente que escribe, ssh o web), parche amux 0024.
  `lenovo-windows` sin autostart (se levanta a demanda con `systemctl start lenovo-windows`) y la GPU T500 en vfio (decisión del dueño 2026-12-10): esa VM Windows automatiza programas de Windows; Zenon/SLCI sigue en hpebook.
- **Sin hub:** `hpebook` es Windows y basta con SSH y RDP (decisión del dueño 2026-12-10).
- **nextcloud:** Ubuntu con Apache en 80/443 y 3 GB de RAM; Nix instalado (multiusuario, osmarg de confianza), Codeman
  construido en osmar y copiado (`standalone/nextcloud.env`: `BUILD=local`, `PROXY=apache`). `nextcloud.or-gm.com` ya no
  apunta a la IP pública sino a la de Tailscale (el registro anterior se sustituyó); `cloud.or-gm.com` sigue siendo el sitio.
  `postgresql@16-main` falla desde antes (sin directorio de datos): no es de este reparto.
- **login-slci.or-gm.com:** el agente APP-LOGIN de slci añade la ruta al túnel de slci con el token de su cuenta;
  el CNAME en or-gm.com ya existe. Si Cloudflare no enruta entre cuentas, hay que buscar otra vía.
- **lenovo (diseño):** contenedor `design-desktop` (Arch + i3 en pantalla virtual) con Blender (MCP en 9876) y CADCraft
  (control en 7979) siempre abiertos, escritorio remoto por VNC/noVNC solo en la tailnet; MCP `cadcraft` y `blender` registrados
  para Claude y Codex. Detalle: `nixos/hosts/lenovo/design-desktop/README.md`. Sesiones de `calc` (DIPRE, KEPCO, IDY…) reanudadas en Codeman.
  Sin GPU en el contenedor (la T500 es de la VM Windows): render por software.
- **Pendiente:** contraseña `NC_PASSWORD` ya entregada (el agente de orgm-nextcloud valida WebDAV); diseño en Lenovo
  (contenedor Arch+i3 con Blender/CADCraft y GPU, MCP cadcraft/blender/gmail, orgm-nextcloud con carpetas en curso);
  x13 apagado: falta su llave SSH.
