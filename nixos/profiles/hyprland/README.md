# Hyprland con paquetes oficiales de NixOS

Este perfil usa directamente `pkgs.hyprland`, su portal, `pkgs.waybar`,
`pkgs.nwg-dock-hyprland` y `pkgs.mpvpaper` del NixOS fijado en `flake.lock`.
El compositor no se modifica; Waybar y el dock llevan los parches de
compatibilidad con su API Lua (véase el informe de dock/anchos). Sus binarios
se obtienen de la caché cuando están disponibles. Los dotfiles se copian
del checkout con `orgm-dot`; NixOS instala los paquetes y servicios y no vuelve
a imponer la configuración de las aplicaciones. Véase [la guía del helper](../../../dotfiles/README.md).

Las anteriores excepciones fijaban Hyprland 0.56.2, nwg-dock 0.4.11 y
mpvpaper 1.9, y parcheaban Waybar para manejar una señal de Caffeine.
Eso generaba derivaciones distintas de las publicadas por NixOS y obligaba
a compilar localmente. Se retiraron también sus entradas de flake sin cambiar
las revisiones de NixOS, Home Manager o Ryoku.

ScrollOverview de [yayuuu](https://github.com/yayuuu/hyprland-scroll-overview)
restaura la vista de workspaces tipo Niri en Alt+Tab y Alt+Shift+Tab. Se compila
contra **el mismo Hyprland 0.55.4**, usando la revisión `cfc23b194ba9378d1606c7aa73060f6ffbe38445`
fijada por su tabla de compatibilidad; no se actualiza el compositor ni se omite
la comprobación ABI. NixOS instala `/etc/scrolloverview.so`. El módulo Lua
`overview` lo registra mediante `hl.plugin.load` al evaluar cada configuración,
no mediante un proceso asíncrono al iniciar. Se conserva scrolling y la vista
vertical a escala 0.5. Flechas y Enter permiten elegir otra ventana; también
se puede hacer clic en la vista.

Osmar, X13 y Envy usan el selector de ventanas de Quickshell por un fallo
del renderer de ScrollOverview. Sway usa su propio selector.
El perfil personal instala HyprGlass 1.2.0 contra el mismo Hyprland 0.57.2.
El modo gaming desactiva el efecto. Win+Shift+Espacio alterna flotante/mosaico.

En Osmar, X13 y Envy, la generación de NixOS instala el selector de shells
y Home Manager configura Win+Alt+P. El módulo
`nixos/profiles/personal-desktop-baseline.nix` publica los archivos comunes
en `/etc/orgm-desktop/fixed` y los actualiza en cada activación. Incluye los
atajos, scripts, menús, bloqueo y configuración base de Hyprland, Sway e i3.
GNOME usa los módulos compartidos de Home Manager y dconf. Una instalación
nueva inicializa los archivos de las sesiones desde la generación.

Los archivos de hardware declarados van en `nixos/hosts/<equipo>` y
`dotfiles/config/hosts/<equipo>`. Los monitores y workspaces configurados
desde NWG Displays, las salidas de Sway, los perfiles Autorandr, los fondos,
los colores generados y los pines siguen siendo editables. Si una activación
reemplaza una edición local de un archivo fijo, guarda la versión anterior
en `~/.local/state/orgm-desktop/fixed/backups/`. Para cambiar un archivo fijo
en los tres equipos, modifica su fuente y ejecuta `nh os switch`.
Los ajustes adicionales por equipo pueden vivir en `hypr/local.lua`,
`sway/local.d/*.conf` e `i3/local.d/*.conf` dentro de `~/.config`.
El perfil base de Hyprland usa Skwd Wall y retira las superficies antiguas
cuando Skwd ya tiene un fondo. El bloqueo base usa
Qylock (`orgm-qylock lock --wallpaper`) con el video de fondo difuminado, o el
último video usado si el fondo es una imagen. Hyprlock queda como respaldo y en
Win+Alt+L. El protector de los 3 minutos reproduce los videos de
`~/Pictures/Wallpapers`.

HyDE aparece en el selector. Win+Shift+T abre su selector de temas instalados
y Win+Ctrl+T abre el importador oficial en Kitty. Win+P abre el selector de
fondos con miniaturas. Win+V abre el historial de HyDE y Win+Shift+P
captura una región, la copia y abre Swappy. La integración aplica
los colores del tema a la barra y al lanzador, y conserva sus fondos por
perfil. En Win+Alt+T → Iconos de Nautilus, «Seguir tema de HyDE» aplica
el paquete de iconos que define el tema activo. El compositor, el dock y
el resto de atajos son los del perfil ORGM.

Para aplicar sin cambiar la generación NixOS, se puede compilar la receta
contra el mismo `pkgs.hyprland` y dejar su salida como GC-root en
`~/.local/state/orgm-hyprland-tools/scrolloverview`. El módulo consulta
`$XDG_STATE_HOME` (por defecto `~/.local/state`) y usa ese `.so` solo si no
existe `/etc/scrolloverview.so`. `orgm-dot --repo <checkout> pull hyprland`
copia los módulos; `hyprctl reload` registra/carga el plugin. Tras una
activación normal, `/etc/scrolloverview.so` tiene prioridad. No usar `hyprpm`
en paralelo para cargar una segunda copia.

Caffeine mantiene su estado mediante `idle_inhibitor.start-activated` en la
configuración generada de Waybar. No se envían señales RT a un módulo que no
las admite. El dock conserva geometría, lanzador y pines editables.

Envy mantiene Ryoku mientras se prueban los dotfiles, junto con Lenovo y ORGM,
con su conjunto compatible de compositor y plugins. Este perfil queda preparado
como alternativa; no se activa por la migración de dotfiles. La integración de KDE Connect
conserva el pequeño portal local existente, independiente del compositor.
