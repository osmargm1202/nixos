# Pruebas de escritorio en Osmar

En Hyprland y Sway, Win+rueda cambia de espacio. En ORGM y Sway, Win+P abre Skwd Wall. El servicio restaura los fondos elegidos al volver a ORGM. `orgm-skwd-wallpaper stop` vuelve al motor de fondos anterior de ORGM.

En Hyprland, `Win+Alt+F12` abre el selector de ORGM, Noctalia, el fork personal de Caelestia y ML4W. Comparten la configuración del compositor. El selector inicia el shell elegido en una unidad de sesión y restaura los servicios de ORGM al volver a la base. [Shell Hub](https://github.com/Snowblind019/Shell-Hub) [Fork de Caelestia](https://github.com/osmargm1202/shell)

ORGM conserva sus fondos por monitor en Skwd Wall. Noctalia, Caelestia y ML4W arrancan con su propio fondo después de detener el motor de ORGM. Las preferencias de cada shell se conservan en `~/.local/state/orgm-shell-trials/`.

`Win+Espacio`, `Win+Alt+Espacio`, `Win+P`, `Win+Shift+P` y `Alt+Tab` abren el lanzador, centro de control, fondo, captura y selector de ventanas del shell activo. `Win+V` abre el historial común de texto e imágenes en todos los perfiles. `Win+Tab` cambia directamente a la última ventana. `Win+Alt+T` elige la apariencia de Nautilus y las aplicaciones GTK para el perfil actual. Los atajos del perfil se pueden personalizar en `~/.config/hypr/shell-keys.lua`. Las claves son `base`, `noctalia`, `caelestia` y `ml4w`.

`Win+Alt+G` alterna el modo juego de Hyprland en todos los perfiles. `Win+Alt+C` alterna la cafeína del perfil activo para mantener la pantalla despierta.

En el selector de apariencia, **Sistema** hereda la preferencia de ORGM. En el perfil de Noctalia, **Auto** aplica la preferencia del selector a la barra y los paneles.

ML4W incluye su dock y Dotfiles Settings. Los ajustes del dock se abren desde la barra lateral en **Widgets → Dock → Settings**. Dotfiles Settings abre los ajustes de apariencia, aplicaciones y lanzador del perfil ML4W.

```lua
return {
  noctalia = { launcher = "SUPER + D" },
}
```

Los equipos con la configuración personal declarativa cargan split-monitor-workspaces junto con el resto del compositor. Cada monitor dispone de diez espacios numerados. [split-monitor-workspaces](https://github.com/zjeffer/split-monitor-workspaces/tree/v0.57.2)

En el primer inicio físico de Hyprland 0.57.2 en Osmar, ScrollOverview falló en el renderizador y disparó el modo seguro. ORGM usa su selector de ventanas de Quickshell en `Alt+Tab` en Osmar.

## Pruebas anteriores

Skwd 1.0.0-beta.29 quedó instalado con los binarios de la revisión `3f80b1922aa6674065970dc6b78fc948960e84d5` de la rama Nix. Las primeras pruebas incluyeron Noctalia 5.6.0 y Caelestia 2.5.0 de la caché firmada de NixOS, más una prueba de Caelestia Desktop HUD con el recorte de profundidad desactivado. [Skwd Wall](https://github.com/liixini/skwd-wall) [Caelestia Desktop HUD](https://github.com/atheon006/caelestia-desktop-hud)

Shell Hub `43ca874ba1d0b200587bca5e1f9fb5d5d7832fc2` quedó preparado con las recetas pedidas en `~/.local/state/orgm-shell-trials/shell-hub`. HyDE con HyDE Themes y HyprDesk están preparados allí. La prueba de cambio completo rechazó reglas incompatibles con 0.55.4. Hyprfocus con *shrink* sigue pendiente de un port para esta versión del compositor. Su código importa `src/desktop/Window.hpp`, que ya está bajo `src/desktop/view/`. [Shell Hub](https://github.com/Snowblind019/Shell-Hub) [hyprfocus](https://github.com/pyt0xic/hyprfocus)

## Prueba aislada con Hyprland 0.57.2

Arrancó con el binario de nixpkgs `11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`, dentro de la sesión 0.55.4. La configuración ORGM pasó el verificador de 0.57.2. Probé los siguientes componentes en la sesión anidada.

- ScrollOverview `3f8df16649dc13ddf6015003f05c6739704f69d0` compiló con las cabeceras de 0.57.2 y cargó correctamente. Con teclado y rueda virtuales, subir y bajar cambió del espacio 1 al 2 y volvió al 1. Dentro de Win+Tab recorrí dos ventanas en ambas direcciones. [ScrollOverview](https://github.com/yayuuu/hyprland-scroll-overview/tree/3f8df16649dc13ddf6015003f05c6739704f69d0)
- El Hyprfocus empaquetado por nixpkgs cargó y aceptó `shrink` para el foco por teclado y ratón. Es el paquete que estaba disponible en la caché firmada. Falta comprobar visualmente el efecto.
- La versión v0.57.2 de split-monitor-workspaces pasó el verificador con la configuración de ORGM. Queda por probar la asignación en una sesión con varios monitores. [split-monitor-workspaces](https://github.com/zjeffer/split-monitor-workspaces/tree/v0.57.2)
- HyDE aceptó la configuración de Shell Hub y dibujó su Waybar tras ajustar las rutas de la copia de prueba. Algunos módulos de Waybar todavía reportaron errores. HyDE Themes quedó en la copia de prueba. [HyDE](https://github.com/HyDE-Project/HyDE)
- HyprDesk 0.3.5 dibujó el escritorio, la barra y las superficies de notificación. Usé el binario publicado, verifiqué su SHA-256 y ajusté el cargador y las bibliotecas en una copia temporal. El bloqueo, los portales y los servicios del sistema requieren validación en una sesión de prueba completa. [HyprDesk 0.3.5](https://github.com/jacquesh82/hyprdesk/releases/tag/v0.3.5)

La sesión de prueba se cerró. El escritorio principal conserva Hyprland 0.55.4. Los registros están en `~/.local/state/orgm-shell-trials/057/evidence`.
