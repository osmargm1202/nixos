# Perfiles RGB del Womier WK75

El servicio selecciona el perfil según la aplicación enfocada. Cada entrada de
[wonder-profiles.json](wonder-profiles.json) puede declarar un `mode`.

- `color` usa el valor `color`, que puede ser un color hexadecimal o `rainbow`.
- `logo` usa el icono instalado que identifica el campo `icon`.
- `image` usa el archivo indicado en `image`. Las rutas relativas se resuelven
  desde el directorio de `wonder-profiles.json`.
- `keys` usa `keyProfile` para colorear las teclas indicadas, como en Dota.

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
segundos. El ciclo de 60 segundos comienza al conectarse el teclado o
reactivarse la iluminación. Los efectos comienzan cada 7,5 segundos.

| Segundos del ciclo | Efecto | Duración |
| --- | --- | --- |
| 7,5 y 37,5 | Arcoíris estrecho hacia la derecha | 1,4 s |
| 22,5 y 52,5 | Arcoíris de ancho completo hacia la derecha | 2,4 s |
| 15, 30, 45 y 60 | Fundido a los colores invertidos y de vuelta | 4 s |

El efecto del segundo 60 ocupa también el inicio del minuto siguiente,
con un solo pase en ese límite.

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
  define su intervalo (`intervalSeconds`), cuánto tarda en aparecer por
  primera vez (`startAfterSeconds`, opcional) y su duración (`durationSeconds`).
- `rainbowSweep` usa `width` para el ancho del arcoíris. Usa `0.42` para el
  estrecho o `1.0` para el completo. `invertFade` divide su duración entre la
  ida al color complementario y la vuelta al color activo. `scrollText` muestra
  las letras mayúsculas A–Z y espacios de `text` con el color indicado en `color`.
- Cuando dos efectos están programados para el mismo instante, el de mayor
  `priority` reemplaza al de menor prioridad en ese turno. El valor implícito
  es `0`. Los de igual prioridad se ejecutan uno después del otro.

Aplica los cambios con `systemctl --user restart wonder-rgb.service`. Las ráfagas
usan únicamente las pulsaciones que el WK75 comunica a Linux.

En Hyprland y GNOME, durante el fundido invertido el WK75 muestra Win, Alt y
Shift en azul y las teclas de los atajos registrados con Win en rojo. Si un
atajo también requiere Shift, Alt o Ctrl, su tecla de acción aparece igual
en rojo. Los colores vuelven al perfil activo al terminar el fundido.

La configuración de escritorio de Envy, `osmar` y X13 inicia el servicio al
entrar en la sesión gráfica. El servicio detecta el WK75 cuando se conecta.
Para volver al perfil integrado del teclado o reactivar el perfil de NixOS:

```sh
systemctl --user stop wonder-rgb.service
systemctl --user start wonder-rgb.service
```

Ejecuta solo la línea que corresponda. El perfil integrado reaparece unos
instantes después de detener el servicio.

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
```

## Logitech G213

El G213 muestra el mismo color en las cinco zonas cuando una aplicación está
activa. Usa el `color` de su perfil o `g213Color` si se especifica. Cuando
queda visible el fondo, toma un tono brillante que esté bien representado
en la imagen.

También ejecuta el arcoíris de ancho completo a los 22,5 y 52,5 segundos,
y el fundido invertido a los 15, 30, 45 y 60 segundos del ciclo. Para probarlos
usa `SIGRTMIN+0` y `SIGUSR1`, respectivamente, con `openrgb-notify.service`
como unidad.

## Logitech G203 LIGHTSYNC

El ratón usa un color uniforme del perfil de la aplicación enfocada o el
tono dominante y brillante del fondo. En modo Direct muestra el arcoíris
largo del ciclo a través de sus tres LEDs. Si el controlador expone solo
el modo Static, muestra el color de base.

```sh
# Probar el arcoíris del ratón al instante
systemctl --user kill --kill-whom=main --signal=SIGUSR1 g203-rgb.service
```
