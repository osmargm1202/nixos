# Perfiles RGB del Womier WK75

El servicio selecciona el perfil según la aplicación enfocada. Cada entrada de
[wonder-profiles.json](wonder-profiles.json) puede declarar un `mode`.

- `color` usa el valor `color`, que puede ser un color hexadecimal o `rainbow`.
- `logo` usa el icono instalado que identifica el campo `icon`.
- `image` usa el archivo indicado en `image`. Las rutas relativas se resuelven
  desde el directorio de `wonder-profiles.json`.
- `keys` usa `keyProfile` para colorear las teclas indicadas, como en Dota.
  `keyProfile` acepta `keyColor` (por defecto el `color` del perfil), `modifiers`
  y `modifierColor` para pintar los modificadores en otro color. Kitty lo usa para
  mostrar en azul Ctrl, Shift y Alt, y en rojo las teclas con atajo `ctrl+shift+…`.

Las entradas antiguas siguen usando `keyProfile` o la opción global `appTheme`
cuando no declaran `mode`. Cada imagen conserva su proporción y se muestrea
en las posiciones físicas de las teclas. Los mapas RGB se guardan en
[wonder-icons.json](wonder-icons.json) y viajan con la configuración.

En Kitty, btop, Codex y Claude Code tienen prioridad cuando se identifica
el proceso local en primer plano, incluido el panel activo de un cliente tmux.
Si varias terminales comparten un proceso de Kitty y no se puede identificar
la activa, se aplica el perfil de Kitty.

## Cambiar una imagen y ver el resultado

Copia la imagen al directorio `images/`, agrega la ruta al perfil de la
aplicación y activa `"mode": "image"`. Desde la raíz del repo, puedes abrir
un entorno con los componentes para compilar y dibujar las vistas.

```sh
nix shell --impure --expr '
  let pkgs = (builtins.getFlake (toString ./.)).inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  in [ (pkgs.python3.withPackages (p: [ p.pillow ])) pkgs.ffmpeg pkgs.librsvg ]
'
python3 nixos/openrgb/build_wonder_icons.py --app WhatsApp
python3 nixos/openrgb/preview_wonder.py ~/Downloads/womier-wk75-perfiles.png
python3 nixos/openrgb/preview_wonder.py ~/Downloads/womier-wk75-whatsapp.png --app WhatsApp
```

Para comparar una alternativa, agrega `--mode logo` o `--mode color` a la
vista de una aplicación. La vista usa los mismos datos y el mismo cálculo RGB
que el servicio. Los archivos de usuario en
`~/.config/openrgb/wonder-profiles.json` y `~/.config/openrgb/wonder-icons.json`
tienen prioridad sobre los archivos del sistema. Tras actualizar esas copias,
aplica el cambio con `systemctl --user restart wonder-rgb.service`.
Para generar una lámina a
partir de esos archivos, pásalos a la vista mediante `--profiles` y `--artwork`.

## Efectos de iluminación

Al pulsar una tecla del Womier WK75, esa tecla toma un color aleatorio durante
0,35 segundos y vuelve al color del perfil activo en un fundido de 1,4
segundos. El ciclo usa el segundo 00 del reloj del sistema como referencia.
Los efectos compartidos arrancan en el mismo turno aunque un servicio se
haya iniciado más tarde. Entre equipos, la coincidencia depende de que sus
relojes estén sincronizados.

| Segundos del ciclo | Efecto | Duración |
| --- | --- | --- |
| 7,5 y 37,5 | Arcoíris estrecho hacia la derecha | 4 s |
| 22,5 y 52,5 | Arcoíris de ancho completo hacia la derecha | 6 s |
| 15 y 45 | Fundido a los colores invertidos y de vuelta | 4 s |
| 30 y 00 | Fundido de teclas de acceso directo | 4 s |

El turno del segundo 00 se ejecuta una vez al cambiar de minuto.

Los efectos se dibujan sobre el perfil de la aplicación o del fondo activo.
El fundido invertido lleva cada canal RGB hacia su complemento en dos segundos
y vuelve al perfil activo en otros dos segundos. El color de una tecla pulsada se
mezcla con el efecto programado a medida que se desvanece. Cuando solo está
disponible el perfil interno del teclado, el servicio usa negro como base de
los efectos y el teclado recupera su perfil al terminar.

Copia [wonder-effects.json](wonder-effects.json) a
`~/.config/openrgb/wonder-effects.json` para personalizarlos.

- Usa `"onKeyPress": false` para desactivar el efecto por tecla. Para el efecto
  `"keyPressEffect": "fade"`, ajusta la pausa con `keyPressHoldSeconds` y el
  fundido con `keyPressFadeSeconds`. Puedes recuperar las ráfagas con
  `"keyPressEffect": "burst"` y ajustar su velocidad con `keyPressSpeed`.
- Usa `"periodic": []` para desactivar los efectos programados. Cada entrada
  define su intervalo (`intervalSeconds`), su posición en el ciclo de reloj
  (`startAfterSeconds`, opcional) y su duración (`durationSeconds`).
- `rainbowSweep` usa `width` para el ancho del arcoíris. Usa `0.42` para el
  estrecho o `1.0` para el completo. `invertFade` divide su duración entre la
  ida al color complementario y la vuelta al color activo. `shortcutFade`
  muestra los atajos del escritorio en el WK75. `scrollText` muestra
  las letras mayúsculas A–Z y espacios de `text` con el color indicado en `color`.
- Cuando dos efectos están programados para el mismo instante, el de mayor
  `priority` reemplaza al de menor prioridad en ese turno. El valor implícito
  es `0`. Los de igual prioridad se ejecutan uno después del otro.

Aplica los cambios con `systemctl --user restart wonder-rgb.service`. Las ráfagas
usan únicamente las pulsaciones que el WK75 comunica a Linux.

En Hyprland y GNOME, durante el fundido de acceso directo el WK75 muestra
Win, Alt y Shift en azul, las teclas de los atajos con Win en rojo y el
resto en gris oscuro. Si un atajo también requiere Shift, Alt o Ctrl, su
tecla de acción aparece igual en rojo. Al terminar, vuelve el perfil activo.

La configuración de escritorio de Envy, `osmar` y X13 inicia el servicio al
entrar en la sesión gráfica. El servicio detecta el WK75 cuando se conecta.
En el arranque normal, `wonder-rgb-console.service` ilumina el teclado en GDM
y en las consolas TTY a partir del inicio de los servicios del sistema. Usa
un blanco cálido como base y ejecuta los arcoíris y el fundido invertido en
sus turnos habituales. Al abrir el escritorio, el servicio de la sesión
recupera el perfil de aplicaciones, fondo y atajos. La iluminación de consola
no lee pulsaciones. El desbloqueo de disco previo al inicio del sistema usa
la iluminación integrada del teclado.

Para volver al perfil integrado del teclado o reactivar el perfil de NixOS:

```sh
systemctl --user stop wonder-rgb.service
systemctl --user start wonder-rgb.service
```

Ejecuta solo la línea que corresponda. El perfil integrado reaparece unos
instantes después de detener el servicio.
Para detener también la iluminación de GDM y TTY en el arranque actual,
usa `sudo systemctl stop wonder-rgb-console.service`.

## Probar un efecto en el teclado

Con el servicio activo, ejecuta una de estas líneas para lanzar ese efecto
en el momento y conservar la programación del ciclo automático.

```sh
# Fundido invertido
systemctl --user kill --kill-whom=main --signal=SIGUSR1 wonder-rgb.service

# Arcoíris corto
systemctl --user kill --kill-whom=main --signal=SIGUSR2 wonder-rgb.service

# Arcoíris de ancho completo
systemctl --user kill --kill-whom=main --signal=SIGRTMIN+0 wonder-rgb.service

# Fundido de acceso directo
systemctl --user kill --kill-whom=main --signal=SIGRTMIN+1 wonder-rgb.service
```

## Logitech G213

El G213 muestra el mismo color en las cinco zonas cuando una aplicación está
activa. Usa el `color` de su perfil o `g213Color` si se especifica. Cuando
queda visible el fondo, toma un tono brillante que esté bien representado
en la imagen.

También ejecuta el arcoíris de ancho completo a los 22,5 y 52,5 segundos,
y el fundido invertido a los 15 y 45 segundos del ciclo. Para probarlos
usa `SIGRTMIN+0` y `SIGUSR1`, respectivamente, con `openrgb-notify.service`
como unidad.

## Logitech G203 LIGHTSYNC

El ratón usa un color uniforme del perfil de la aplicación enfocada o el
tono dominante y brillante del fondo. Tiene dos ondas cortas de 4 segundos
(segundos 7,5 y 37,5), dos largas de 6 segundos (22,5 y 52,5) y un fundido
invertido de 4 segundos (15). Los turnos coinciden con los del teclado.
Las ondas usan el modo nativo Color Wave del mouse cuando está disponible
y después de cada efecto se recupera el color activo.

```sh
# Onda larga, onda corta y fundido invertido, respectivamente
systemctl --user kill --kill-whom=main --signal=SIGUSR1 g203-rgb.service
systemctl --user kill --kill-whom=main --signal=SIGUSR2 g203-rgb.service
systemctl --user kill --kill-whom=main --signal=SIGRTMIN+0 g203-rgb.service
```
