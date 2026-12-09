# Reparto de equipos (2026-12-09)

Fuente de verdad del reparto de responsabilidades entre equipos. Cada equipo trabaja en su
plataforma y solo en lo suyo; cada servidor es su propio hub de agentes (Codeman,
`services.orgm-agents`) con su dominio, y los agentes de cada equipo viven en tmux
(accesibles por SSH). No es autorización operativa: verificar el estado real antes de actuar.

| Equipo (Tailscale) | Rol | Hub (Codeman) | Login (app-login) |
|---|---|---|---|
| `lenovo` (config `lenovo-server`) | Diseño: cálculo, planos, Blender/CADCraft | `dis.or-gm.com` | `login-lenovo.or-gm.com` |
| `macbook13` | Automatizaciones y procesos administrativos | `orgm.or-gm.com` | `login-macbook13.or-gm.com` |
| `orgm` (config `orgm-server`, HP EliteDesk) | Servidor y backups | `orgm-server.or-gm.com` | `login-orgm.or-gm.com` (ya existe) |
| `slci` (VPS, fuera de este repo) | Plataforma y procesos de SLCI y sus clientes | `slci.slci.or-gm.com` | `login-slci.or-gm.com` |
| `hpebook` (tablet Windows 11) | Automatización Zenon y procesos SLCI | `zenon.or-gm.com` | `login-hpebook.or-gm.com` |
| `nextcloud` | Plataforma de la nube (acceso a archivos) | `nextcloud.or-gm.com` | `login-nextcloud.or-gm.com` |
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

## Estado y pendientes del reparto

- Cambios de configuración ya escritos (en este repo): dominios del hub y regla `login-<nombre>`,
  `macbook13` como servidor (`nixos/hosts/macbook13/server.nix`), módulo compartido
  `nixos/apps/orgm-admin-host.nix` (antes `lenovo/orgm-admin.nix`, con
  `orgm.adminHost.enable`), Lenovo con hub `dis.or-gm.com`.
- **Orden obligatorio del DNS:** Lenovo pasa a `dis.or-gm.com` **antes** de que macbook13 gestione
  `orgm.or-gm.com` (`orgm.macbook13.hubDns = true`); si no, dos hosts se disputan el registro.
- **El traspaso de servicios Lenovo → macbook13 NO está autorizado todavía.** Hasta entonces Lenovo
  sigue sirviendo admin, Vaultwarden, túnel y automatización.
- `hpebook` no tiene agente propio todavía; `nextcloud` no admite SSH de `osmarg`.
- Accesos personales: `x13`, `osmar` y `envy` ya están en la lista de dispositivos de confianza de
  app-login; falta repartir sus llaves SSH públicas a todos los equipos (x13 y envy estaban apagados).
