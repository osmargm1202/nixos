# Terminal ORGM para servidores

`server/install.sh` replica Bash y tmux por usuario en Ubuntu/Debian y Arch.
Es independiente del `install.sh` de la raíz, que instala/configura NixOS.
El checkout real de este equipo está en `~/Hobby/nixos`, no en `~/Code/nixos`.

## Qué se comparte

- `server/dotfiles/.bashrc` y `~/.config/bash/terminal.bash`: historial,
  prompt, aliases, navegación, rutas de herramientas e integración opcional
  con Starship, Zoxide, Atuin, fnm, Eza y neofetch.
- `orgm-carpetas` crea las [estructuras de proyecto y de administración
  mensual](../dotfiles/README.md#carpetas-de-proyecto-y-administración).
  Se actualiza al volver a ejecutar el instalador completo.
- `~/.local/bin/tmux` fuerza `-u` también en SSH no interactivo y lanzadores como
  Codeman, que no cargan las funciones de Bash. Busca el ejecutable del sistema
  en PATH y omite su propia ruta para evitar recursión. Se instala también con
  `--tmux-only`; no reemplaza `/usr/bin/tmux`. El lanzador debe tener
  `~/.local/bin` antes del directorio del binario del sistema en PATH.
  Los clientes ya conectados conservan su modo anterior: reconectar el cliente
  mediante `tmux -u attach`, sin cerrar el servidor ni sus sesiones.
- Funciones `codex` y `claude` con los permisos de los lanzadores de NixOS,
  y `omp` con resolución de sus assets cuando se instala con Bun.
- Comandos `codex-install`, `claude-install`, `omp-install` y sus variantes
  `*-update`, junto con `bun-install`, `blesh-install` y `blesh-update`.
  Se instalan los helpers; los binarios se descargan cuando se invocan.
- La misma `.blerc` de NixOS: edición Emacs, sugerencias de comandos/historial
  y separador entre comandos. Detecta ble.sh local o de `/usr/share/blesh`
  (incluidos paquetes de Arch); FZF añade atajos y previews de texto para SSH.
- El mismo `starship.toml` de NixOS, que se utiliza si Starship está instalado.
  Se copia a `~/.config/starship.toml`, con `scan_timeout = 200`,
  `command_timeout = 1000` y `netns` desactivado para evitar trabajo innecesario
  y avisos al explorar carpetas frías por SSH.
  Sus iconos requieren una Nerd Font en el terminal del dispositivo cliente.
- Neofetch automático solo en terminales interactivas, fuera de tmux,
  sin redirección y una vez por shell. El comando manual sigue disponible.
- `dotfiles/config/users/osmarg/programs/tmux/.tmux.conf`: la misma configuración del escritorio:
  Ctrl-a, mouse, copia vi, tema, atajos y fecha española. La opción
  `extended-keys-format` se configura únicamente si el tmux instalado la admite.
- `tmux-resurrect` y `tmux-continuum`: descargas HTTPS fijadas a commits,
  sin TPM ni rutas `/nix/store` en los servidores.
- Restauración de tmux y de conversaciones de Claude Code, Codex, Pi, OMP y
  OpenCode al encender, antes del login. El instalador habilita `linger`,
  `tmux-session.service` y `tmux-session-save.timer` para el usuario.
  Guarda cada minuto, incluso sin clientes conectados, y de nuevo al apagar.
- `~/.bashrc.local`: archivo opcional para ajustes privados de cada host;
  el instalador no lo modifica. No se replican rutas de Villarpando, zona horaria,
  credenciales, claves SOPS ni configuraciones gráficas.

No cambia Fish, el shell de login, firewall, DNS ni NixOS.
Los servicios que administra son las unidades de usuario de tmux indicadas arriba.
Rechaza destinos gestionados por Nix/Home Manager: en el escritorio se debe
seguir usando Home Manager, no este instalador.

## Uso en el servidor destino

Desde un checkout que incluya estos archivos:

```bash
bash server/install.sh --source "$PWD" --dry-run --no-plugins
bash server/install.sh --source "$PWD"
# Herramientas nativas adicionales, con sudo cuando sea necesario:
bash server/install.sh --source "$PWD" --packages
# Copiar solo tmux sin reemplazar Bash:
bash server/install.sh --source "$PWD" --tmux-only
# Preparar la persistencia sin habilitar servicios ni linger:
bash server/install.sh --source "$PWD" --no-autostart
```

`--no-plugins` instala tmux básico y un loader vacío; si antes había plugins,
respalda y sustituye su loader, y deshabilita sus unidades de persistencia
instaladas previamente para el usuario actual. Conserva los datos y `linger`.
`--no-autostart` instala los archivos de persistencia sin cambiar el estado
de los servicios; las unidades que ya estaban habilitadas siguen habilitadas.
`--home DIR` permite instalar en un HOME aislado: cuando no es el HOME de la
cuenta actual, nunca ejecuta `systemctl`, `loginctl` ni sudo para activar servicios.
`--tmux-only` conserva Bash y sus perfiles, e incluye los launchers necesarios
para registrar las conversaciones. `--help` lista las opciones.
El modo `--dry-run` puede descargar/stagear archivos temporales, pero no modifica
el HOME ni instala paquetes.

El instalador muestra el destino y cinco etapas desde que comienza: preparación,
obtención de archivos/plugins, comprobación de destinos, dependencias y aplicación
de la configuración. Anuncia cada descarga antes de iniciarla y al completarla;
en una terminal muestra además una barra de progreso. Informa de los respaldos y
de las etapas omitidas por las opciones elegidas. Si una operación falla, indica
la etapa y termina sin anunciar éxito. Las descargas tienen límite de conexión
de 15 segundos, de duración total de 5 minutos y de inactividad de 30 segundos.

`--packages` instala tmux, Python 3, procps/procps-ng, util-linux (flock),
hostname/inetutils, diffutils (cmp), git, curl, bash-completion, neovim, ripgrep,
fd-find/fd, fzf, zoxide, btop, jq, rsync, bat, file, tree, unzip y xz.
Los helpers para Bun, ble.sh y los agentes se ejecutan por separado; no instala
Starship, Atuin ni neofetch. Las versiones dependen de la distro;
replicar estos dotfiles no garantiza versiones de paquetes idénticas.
Arch utiliza `pacman -S --needed`, nunca `pacman -Sy`; si sus repositorios locales
están desactualizados, primero debe resolverse la actualización normal del sistema.
No se hace un upgrade completo de servidores automáticamente.

## Restauración al encender y agentes

La instalación normal con plugins activa la persistencia en Arch y Ubuntu/Debian
con systemd. Ejecutar el instalador con el usuario que utilizará los agentes:

```bash
bash server/install.sh --source "$PWD" --packages
tmux -u attach
```

El instalador usa `loginctl enable-linger` para arrancar el gestor del usuario al
encender y mantenerlo después del logout. Si la política del host requiere
privilegios, reintenta ese comando con sudo y explica el motivo. La administración
de las unidades usa `systemctl --user` desde la cuenta actual.
Al arrancar espera hasta 30 segundos a NetworkManager o systemd-networkd, cuando
están activos, antes de restaurar las conversaciones. Si no hay red, abre el
estado guardado para que puedas conectarte.

Los scripts compartidos de `nixos/tmux/` se copian a `~/.local/lib/orgm-tmux/`.
Los launchers en `~/.local/bin/` y las unidades en `~/.config/systemd/user/`
utilizan Python/Bash y los plugins locales, sin necesitar Nix. OpenCode no
necesita Bun para registrar su sesión: el helper conserva su configuración
JSONC con Python. Pi y OMP mantienen los runtimes que requieren sus propios CLIs.

```bash
systemctl --user status tmux-session.service tmux-session-save.timer
journalctl --user -u tmux-session.service -u tmux-session-save.service
tmux-session save
```

Abre `codex`, `claude`, `pi`, `omp` u `opencode` dentro de tmux. Se guarda el ID
o archivo exacto de cada conversación; dos paneles en una carpeta se recuperan
por separado. Al restaurar se envía la instrucción de revisar el estado y
continuar la última tarea autorizada. Si terminó, se pausó o necesita información,
el agente debe esperar. No se copian conversaciones ni credenciales de otra PC.
Los clientes necesitan sus credenciales vigentes y acceso a la red.

Codex usa un backend por panel (`--no-daemon`) para identificar su conversación.
Pi/OMP cargan una extensión explícita y OpenCode 1.4.3 un plugin de TUI. Las
opciones de permisos siguen en las funciones interactivas de Bash: el nuevo
launcher de Codex conserva `command codex ...` con los permisos normales.
El instalador mantiene `~/.local/bin` delante de los clientes de fnm.

Para reabrir las conversaciones esperando tu intervención, edita
`~/.config/tmux/persistence.conf` y recarga tmux:

```tmux
set -g @orgm-agent-auto-continue off
```

```bash
tmux source-file ~/.tmux.conf
```

Después de preparar otro HOME o usar `--no-autostart`, ejecuta desde una sesión
de ese usuario para activar el arranque:

```bash
loginctl enable-linger "$USER"  # sudo si la política del host lo requiere
systemctl --user daemon-reload
systemctl --user enable --now tmux-session.service tmux-session-save.timer
```

En contenedores o WSL sin systemd, `--no-autostart` prepara los archivos y permite
usar el guardado/restaurado manual. La instalación normal informa del error
si no puede habilitar el arranque; no anuncia que esté activo.
Más detalles y compatibilidad: [tmux y agentes](../docs/tmux-agents.md).
[Documentación de linger](https://www.freedesktop.org/software/systemd/man/257/loginctl.html).

Todos los recursos se descargan antes de reemplazar configuraciones.
Los archivos cambiados, incluidos symlinks, se respaldan en:

```text
~/.local/share/orgm-dotfiles/backups/<fecha-hora-pid>/
```

Una reinstalación idéntica no crea nuevos respaldos. Los perfiles de login de
Bash conservan su contenido; si no cargan `.bashrc`, se añade un bloque con respaldo.
La `.bashrc` anterior **se sustituye**: trasladar sus particularidades deseadas
al archivo `.bashrc.local` desde el respaldo. Los comandos ya presentes en
`.profile`/`.bash_profile`, por ejemplo banners, no se eliminan automáticamente.

Abrir una nueva sesión Bash para aplicar los cambios. Para sesiones tmux existentes:

```bash
tmux source-file ~/.tmux.conf
```

Todas las llamadas interactivas a `tmux` desde Bash fuerzan `-u`, incluidos
`ta` y `tn`. Los lanzadores del escritorio también lo hacen. Esto evita que
un SSH sin `LANG`/`LC_CTYPE` haga que tmux filtre acentos y otros caracteres.
Recargar `.tmux.conf` no cambia la capacidad UTF-8 de un cliente ya conectado:
desconectar con **Ctrl-a q** y reconectar con `tmux -u attach`, sin cerrar
las sesiones ni los programas. Comprobar con:

```bash
tmux list-clients -F '#{client_name} utf8=#{client_utf8}'
printf 'Prueba: áéíóú ñ Ñ ü ¿¡ ✓\n'
```

El instalador configura Bash y no cambia el shell de login. Si el usuario
utiliza otro shell, entrar con `bash` para cargar esta configuración.

ble.sh 0.3.4 (paquete estable de Arch) no tiene `ble-face`, `blehook` ni el
soporte RGB del prompt de 0.4. La `.blerc` admite su API antigua sin errores,
pero para conservar los colores RGB y disponer del separador y los atajos FZF,
ejecutar `blesh-install` y abrir una nueva sesión Bash. Se prefiere esta copia
local a la de `/usr/share/blesh`; no se reemplaza el paquete del sistema.
Al aplicar estos cambios a otros servidores con esa versión antigua, ejecutar
el instalador completo y después `~/.local/bin/blesh-install` con el mismo usuario.

El prompt compartido usa Noctalia. El perfil Ryoku administra su propio prompt
Mythos, así que su diseño y paleta pueden diferir aunque SSH y tmux funcionen
correctamente. El servidor no configura los colores de fondo de Kitty.

## Instalar las herramientas de terminal y desarrollo

Después de instalar los dotfiles y las dependencias con `--packages`:

```bash
exec bash
bun-install
blesh-install
codex-install
claude-install
omp-install
exec bash
```

Ejecutar los helpers con el usuario que utilizará los agentes. Bun y los paquetes
se instalan en HOME; no requieren `sudo`. `bun-install` usa el instalador oficial
sin añadir bloques a Fish ni a los perfiles de Bash. `blesh-install` descarga el
nightly oficial precompilado, instala en `~/.local/share/blesh` y no requiere make
ni gawk. El segundo `exec bash` carga el editor de línea recién instalado.

Los instaladores de agentes prefieren Bun. Codex también admite npm/pnpm con
prefijo de usuario; Claude usa su instalador nativo si no encuentra Bun, para
funcionar también en Ubuntu sin Node reciente. OMP requiere Bun (actualmente
1.3.14 o superior según upstream). `*-update` repite la instalación de la última
versión; `blesh-update` vuelve a descargar el nightly. Sus descargas no están
fijadas a una revisión y requieren conexión a Internet.

`codex` añade `--dangerously-bypass-approvals-and-sandbox` y `claude` añade
`--dangerously-skip-permissions` al iniciar conversaciones. Estos permisos son
los del usuario que ejecuta el agente; no conceden root. Comandos administrativos
como `codex login`, `codex remote-control pair`, `claude auth` y
`claude remote-control` conservan sus argumentos originales. Para ejecutar
directamente el CLI con sus permisos habituales, usar `command codex ...` o
`command claude ...`. Las cuentas se autentican en cada servidor; este instalador
no copia sesiones ni credenciales desde NixOS.

Las rutas `~/.local/bin`, Bun, npm, pnpm, Cargo, Go y OpenCode se incorporan sin
duplicarse al recargar Bash. Los módulos del instalador se leen desde
`~/.config/bash`, incluso si el host utiliza un `XDG_CONFIG_HOME` diferente.

Con ble.sh + FZF están disponibles los atajos de Emacs de NixOS:

| Atajo | Acción | Dependencia adicional |
| --- | --- | --- |
| Alt+R | Historial con FZF | — |
| Alt+F | Insertar un archivo con preview | fd/fdfind |
| Alt+C | Cambiar de directorio con preview | fd/fdfind |
| Alt+P | Buscar procesos | pgrep |
| Alt+A | Traducir la línea a un comando | aichat, si está instalado |

`switch-preview` y `dir-preview` funcionan sin escritorio, con Bat/Tree/Eza si
están disponibles y alternativas con herramientas básicas. Se conservan `gst`,
`gdiff`, `gp`, `ta`, `tn`, `back-op`, `backtrack-op`, `za` si existe Zellij y
`cheat` si hay Curl/FZF/Bat. Las funciones de NixOS, Flatpak, emuladores y apertura
de páginas en un escritorio no se trasladan al servidor.

Fuentes de los instaladores:
[Codex](https://learn.chatgpt.com/docs/developer-commands),
[Claude Code](https://code.claude.com/docs/en/setup),
[OMP](https://github.com/can1357/oh-my-pi),
[ble.sh](https://github.com/akinomyoga/ble.sh#quick-instructions).

## Win+D: SSH directamente en tmux

Los selectores de i3 y Hyprland abren Kitty con `ssh -t <destino> 'tmux -u attach'`.
No dependen del alias remoto `ta` ni de que el shell remoto sea Bash.
Se conectan a una sesión existente; no crean una nueva si no hay sesiones.

La lista muestra primero los últimos destinos seleccionados, de más reciente a
menos reciente; los servidores sin historial quedan después en orden alfabético.
El historial es compartido entre ambos perfiles y persiste en
`${XDG_STATE_HOME:-~/.local/state}/orgm-ssh-host/recent-hosts`.
Cada selección promueve el servidor, incluso si la conexión luego falla.
Se conserva una sola entrada por host/puerto, con el último usuario elegido.

También se puede escribir `usuario@servidor`; ese destino queda recordado.
Los destinos `[host]:puerto` y `usuario@[host]:puerto` conservan su puerto.
En Hyprland, un destino que ya incluye usuario evita el paso de elegirlo otra vez.
Eliminar un known host desde ese selector también limpia su historial reciente.

## Copiar desde tmux por SSH

Arrastra y suelta para copiar. El `tmux` que contiene SSH u otro `tmux` pasa
el arrastre a esa sesión. Los servidores de `tmux` ya iniciados se pueden
actualizar con `tmux source-file ~/.config/tmux/clipboard.conf`, usando el
mismo socket que la sesión.

- En Kitty usa `ssh servidor`. Si el servidor todavía carece de
  `xterm-kitty`, usa `kitten ssh servidor` para instalar su terminfo.
- En GNOME Console, desde una pestaña sin `tmux` local, usa
  `ssh-portapapeles servidor`. El puente se cierra con la conexión SSH.

## Publicación en custom.or-gm.com/install

Primero publicar estos cambios en `osmargm1202/nixos`, rama `main`.
Después crear DNS proxied y una regla de redirect HTTPS exacta:

```text
Host: custom.or-gm.com
Path: /install
Status: 302 o 307
Location: https://raw.githubusercontent.com/osmargm1202/nixos/main/server/install.sh
```

La regla no debe reenviar los otros paths a servicios privados. DNS solo no hace
una redirección HTTP. Cloudflare permite servir este redirect sin añadir un
servidor de aplicación ni abrir puertos.
Una vez publicado y verificado:

```bash
curl -fL https://custom.or-gm.com/install -o /tmp/orgm-dotfiles-install.sh
# Revisar el archivo antes de ejecutarlo. No ejecutar todo el script con sudo.
bash /tmp/orgm-dotfiles-install.sh --dry-run --no-plugins
bash /tmp/orgm-dotfiles-install.sh --packages
```

Por defecto los dotfiles se obtienen de `main`. Para una revisión inmutable,
usar el mismo commit tanto para el script como para sus recursos:

```bash
export ORGM_DOTFILES_BASE_URL="https://raw.githubusercontent.com/osmargm1202/nixos/$REV"
curl -fL "$ORGM_DOTFILES_BASE_URL/server/install.sh" -o /tmp/orgm-dotfiles-install.sh
bash /tmp/orgm-dotfiles-install.sh
```

`REV` debe ser el commit publicado elegido. Validar DNS, certificado HTTPS,
respuesta redirect y descarga final antes de anunciar el endpoint como operativo.

## Decisión: paquetes nativos ahora, Nix opcional

Revisión del 30 de septiembre de 2026:

| Servidor | Sistema / shell de login | Disco raíz | Nix |
| --- | --- | --- | --- |
| `osmarg@server.slci.stream` | Ubuntu 24.04 / Bash | 14 % usado, 251 GB libres | No instalado |
| `osmar@nextcloud.or-gm.com` | Ubuntu 24.04 / Bash | 95 % usado, 46 GB libres | No instalado |
| `osmarg@server.or-gm.com` | Arch / Fish | 66 % usado, 77 GB libres | No instalado |

En `slci` no había archivo de configuración tmux: se copió la configuración local
al servidor. Se corrigió únicamente el arranque automático de neofetch en su
`.bashrc`, conservando sus ajustes de host; respaldo:
`~/.bashrc.before-orgm-tmux-20260930`. No se desplegaron dotfiles ni paquetes en los
otros dos servidores. Nextcloud tiene además neofetch incondicional en `.profile`;
el instalador conserva ese perfil y no elimina ese banner ajeno a `.bashrc`.

Para este alcance, Bash + paquetes nativos evita un segundo gestor y un daemon.
Nix es viable en Ubuntu/Arch **sin migrar a NixOS**. Con Home Manager standalone
aporta dotfiles declarativos, versiones de herramientas fijadas mediante lock y
generaciones para rollback. A cambio requiere instalación/integración de Nix,
`/nix/store`, gestión de generaciones/GC y cuidado adicional con Fish y PATH.
El rollback de Home Manager no revierte servicios, datos, apt ni pacman.
No añadir Nix a Nextcloud con el disco ya al 95 %.

Si se necesitan versiones exactamente iguales y rollback de herramientas,
probar Nix + Home Manager standalone primero en `slci`, manteniendo los servicios
nativos. El instalador actual no lo instala automáticamente.

Referencias oficiales:
- [Instalación Nix; multi-user recomendado en Linux](https://nix.dev/install-nix.html).
- [Home Manager standalone e integración de shell](https://nix-community.github.io/home-manager/installation/standalone.html).
- [Generaciones y rollback de Home Manager](https://nix-community.github.io/home-manager/usage/rollbacks.html).

## Verificación realizada

- `python3 tests/server-persistence.test.py`: recursos portables compartidos,
  HOME alternativo sin efectos en el host, idempotencia, dry-run, rechazo de
  destinos Nix, activación de unidades y fallback a sudo simulados.
- `python3 tests/tmux-session.test.py /ruta/home/.local`: guardado real sin
  clientes, reinicio del servidor tmux y restauración de seis conversaciones
  simuladas de los cinco clientes, sin llamadas a proveedores.
- Instalación y restauración con plugins reales en contenedores Ubuntu 24.04
  (tmux 3.4, Python 3.12) y Arch (tmux 3.8, Python 3.14), usando la configuración
  completa y shells de login. Las unidades y `linger` se verifican con mocks;
  no se reinicia un host físico durante estas pruebas.
- `bash tests/server-bash-banner.bats.sh`: terminal con banner, tmux sin banner,
  invocación manual, recarga, redirección y ejecución no interactiva.
- `bash tests/server-installer.bats.sh`: dry-run, fallo de staging sin modificar
  dotfiles, respaldo de symlink, perfil de login preservado, idempotencia,
  helpers ejecutables, rechazo de destinos Nix y tmux-only.
- `bash tests/server-terminal.bats.sh`: flags de permisos, subcomandos de login
  y acceso remoto, stdin preservado, instaladores con gestores simulados,
  prefijos de usuario, fallback nativo de Claude, descargas fallidas, assets de
  OMP, rutas sin duplicados, navegación, previews y llamadas tmux con UTF-8
  desde Bash de servidor y escritorio.
- `bash tests/bash-blesh-emacs.bats.sh`: API estable 0.3 y actual 0.4,
  sin invocar funciones ausentes; edición Emacs y widgets conservados.
- `bash tests/terminal-utf8.bats.sh`: cliente tmux real en socket aislado,
  con `LC_ALL=C`; verifica `client_utf8=1` y salida con acentos.
- En `server.or-gm.com`, instalación con respaldo y restauración aislada
  comprobada: login SSH real con ble.sh 0.4, secuencias RGB intactas y sin
  avisos de Starship ni funciones ausentes. Misma lista de panes y PIDs antes
  y después; los clientes previamente conectados requieren reconexión.
- Instalación real de Bun 1.4.2 y ble.sh nightly en HOME temporal; perfiles
  conservados, carga en PTY interactiva, Emacs, sugerencias y widgets de FZF
  verificados también con un `XDG_CONFIG_HOME` diferente.
- Descarga e instalación standalone mediante un servidor HTTPS local de prueba;
  primer perfil Bash e instalación repetida verificados.
- Instalación tmux-only real en `slci`, recarga sin perder `slc-manage`, atajos S/R
  de plugins y guardado real de una sesión de prueba con resurrect, en socket aislado.
- Opción de extended keys verificada en tmux 3.4 remoto y en tmux local reciente.
- Planes `--dry-run --packages` ejecutados en Ubuntu y Arch, sin modificar sus HOME.
  No se ejecutó una instalación de paquetes ni se publicó el dominio.
