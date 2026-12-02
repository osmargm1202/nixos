# zbook

HP ZBook 15u G3 de `hm`. El DxDiag reportó UEFI, 8 GB de RAM, Intel HD 520,
AMD FirePro W4190M, Intel Wireless-AC 8260 y un disco SATA ST320LT007 de 320 GB.
Se instaló NixOS en el disco completo con un `/home` nuevo. La generación 1
arrancó desde el disco el 2026-12-01 y se comprobó SSH como `hm`.

## Instalación y recuperación

La instalación usa GPT, una ESP FAT32 de 1 GiB y el resto para LUKS2 con
frase de paso. Dentro de `cryptroot` está Btrfs con los subvolúmenes
`@`, `@home`, `@nix`, `@log` y `@snapshots`. Hay zram y el sistema
arranca con systemd-boot.

La instalación usa la ESP con PARTUUID `cbc69fa0-6e39-4f25-9ad5-dc0a6a912c07`
y el volumen LUKS con UUID `a18e2cf2-aa07-460d-9a0a-22ea6da684d0`. Para
reparar el arranque desde el instalador, abrir el LUKS existente y comprobar
los cinco subvolúmenes y que `/mnt/boot` es esa ESP. Las credenciales locales
se provisionaron fuera del repositorio. Home
Manager inicializa dotfiles editables desde `/home/hm/Hobby/nixos`.

## Escritorios y aplicaciones

SDDM arranca con Sway seleccionado y permite elegir GNOME, Hyprland o i3
ligero (X11). i3 utiliza Xterm con los recursos del perfil ligero de `hm`.
i3 abre Rofi con el tema compacto de `hm` en Win+Espacio, muestra atajos con
Win+F1 y abre el historial Clipcat con Win+V. Hyprland usa el launcher
con tema de Wayland y abre Brave con Win+W.
Impresión y escaneo usan el módulo compartido. Programas, emuladores, Steam,
Flatpaks y webapps se seleccionan desde `nixos/users/hm.nix`.

Brave Origin abre enlaces y HTML. Los lanzadores del catálogo usan Chromium con
Widevine y un directorio por webapp en `~/.local/share/chromium-webapps/`.

GNOME comparte los atajos de `x13`: Win+Q cierra la ventana, Win+Enter
abre o enfoca Consola, Win+W abre o enfoca Brave, Win+E abre o enfoca
Archivos, Win+A abre ORGM AI, Win+V abre el historial del portapapeles y
Win+M abre las notificaciones. Win+Espacio cambia entre US y Latam.
Se instalan las extensiones compatibles de `x13` para `hm`. GNOME descubre
la extensión nueva de atajos en el siguiente inicio de sesión.

El perfil usa Xwayland de la caché oficial. El núcleo arcade FBNeo del
catálogo de `hm` requirió compilación en el equipo constructor porque su
binario disponible carecía de una firma aceptada por las claves configuradas.

## Huella

El instalador identifica un Validity VFS495 (`138a:003f`). Se usa el
[controlador comunitario VFS495](https://github.com/Ahmad-b1995/vfs495-driver)
fijado en Nix con el backend TOD de libfprint. Los datos necesarios se extraen
del SoftPaq de HP. `fprintd` reconoció el lector y completó el registro
de una huella de `hm`. Se confirmó el inicio en Sway desde SDDM con huella
y el desbloqueo con huella mediante Qylock en Sway.

Sway y Hyprland usan Qylock con
contraseña y huella en paralelo. En SDDM e i3lock, iniciar el intento de
huella con Enter en el campo vacío. Sus reglas PAM prueban el lector durante
hasta 10 segundos y conservan la contraseña como respaldo. Probar ambos
métodos en el equipo. La fase LUKS conserva su propia frase de paso.
GNOME 50 requiere GDM para activar su bloqueo nativo.

Material You Dark es el tema predeterminado de Qylock y SDDM. Al elegir
otro tema, el mismo enlace del sistema lo aplica al bloqueo y al siguiente
inicio del selector SDDM. En Material You Dark, Enter con el campo de
contraseña vacío inicia la autenticación por huella.

## Verificación del primer arranque

Se verificaron los montajes, el inicio de sesión en GNOME y Sway Wayland,
la pantalla interna a 1920×1080, Home Manager, SSH, CUPS, los ejecutables
de Brave y Chromium, Brave como manejador HTTPS y los seis Flatpaks de `hm`.
OBEX terminó con error al salir de GNOME. El servicio volvió a iniciar en
Sway y reclamó su nombre D-Bus, con cero unidades fallidas en la comprobación
posterior. Quedan pendientes las pruebas físicas de Hyprland, i3 y de una
impresora conectada.
