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
