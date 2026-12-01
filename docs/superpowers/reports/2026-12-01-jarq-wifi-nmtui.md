# Jarq: diagnóstico Wi-Fi y reemplazo del selector

## Evidencia

Se esperó el reinicio solicitado y se verificó SSH por LAN `10.0.0.98` y Tailscale
`100.122.22.48`. El sistema inicial era `mkrlzsk0ncvqc3jj8ajhxdyv9hsyvy2n`, con
kernel `7.0.10-zen1`, Broadcom STA `wl` y NetworkManager 1.56.0. La fuente exacta
estaba en Jarq `~/Hobby/nixos-touch-polling-004d55e`, revisión 004d55e limpia.

El journal del arranque anterior registra renovación GTK TKIP a las 18:09:50,
notificaciones repetidas, desconexión 18:09:52, rechazo de asociación y timeout.
También hay fallos anteriores de asociación y solicitudes de secretos sin agente,
y warnings cfg80211 en el arranque prolongado de noviembre. Esto apunta a una
combinación problemática de enlace/seguridad/controlador; no prueba una causa única.

ORGM y ORGM5G anuncian WPA/WPA2 mixto con group_tkip. ARCH anuncia WPA2 con
pair_ccmp/group_ccmp y mostraba señal 82 frente a 49. Este equipo administrador ya
estaba conectado a ARCH en el mismo LAN. Se reutilizó el perfil guardado de Jarq,
sin recuperar ni publicar sus contraseñas, con reversión de dos minutos preparada.
La conexión se verificó y se canceló la reversión: ARCH mantuvo `10.0.0.98`, gateway
`10.0.0.1`, acceso a `1.1.1.1` y DNS; el supplicant confirmó PTK=CCMP GTK=CCMP.

## Cambios

El launcher abre `nmtui connect` en Kitty fullscreen, con fuente grande y ventana
reutilizable. Tiene entrada Wi-Fi en el catálogo, botón del encabezado y acceso en
la barra táctil. Se retiraron el selector QML, el backend propio de contraseñas y
sus acciones. Las ventanas de red quedan fuera de las capturas de tarjetas en
segundo plano. Se integró el sondeo persistente de la barra que ya estaba instalado,
retirando su parche local duplicado del snapshot de despliegue.

La sesión media puede modificar perfiles de NetworkManager, incluidos los del
sistema, sin un agente de autorización adicional; no se concede sudo. Los secretos
siguen en los keyfiles privados de NetworkManager. El servicio de metadatos Wi-Fi
conserva esos archivos, desactiva ahorro de energía y usa MAC física y reintentos
ilimitados. ARCH tiene prioridad 100. No es un watchdog: no activa redes ni revierte
una desconexión manual. Se habilita log INFO para diagnosticar futuras caídas.

El kernel, wl, Quickshell y reproductores se reutilizaron con sus mismos outputs.
Se hidrató el constructor Lenovo desde los binarios de Jarq y cachés existentes,
sin desactivar require-sigs ni ampliar claves de confianza. No se activó Lenovo.
La fuente de despliegue parte del sistema real de Jarq y preserva los otros inputs;
el repositorio principal solo actualiza el nodo multimedia y los archivos de esta
función. No se modificó el router ni se pusieron secretos en el store o este informe.

## Validación y aceptación

- 346 pruebas unitarias; navegador del mando con 189 acciones aprobadas.
- Prueba del script de perfiles con NetworkManager simulado: sin activar/desactivar
  conexiones, leer PSKs ni modificar Ethernet; conserva preferencias de redes ajenas.
- Perfil ARCH, gateway, Internet y DNS comprobados antes y después de la aplicación.
- La clave del mando y el registro de dispositivos conservaron sus sumas.
- Polkit confirma modify.system=yes para media; el servicio de perfiles terminó
  con éxito y los permisos/MAC/reintentos se verificaron en el perfil real.
- Los servicios de sistema y sesión están activos, sin unidades fallidas. La barra
  responde a IPC, online/ready verdaderos y sin error. nmtui ejecuta su ayuda como media.
- Se omitió abrir la ventana de red encima de YouTube al detectar interacción del
  usuario durante la verificación; se solicitó prueba física del botón. Esa aceptación
  y la estabilidad durante futuras renovaciones GTK siguen pendientes.

Las comprobaciones de red son evidencia inmediata favorable, no una garantía de
estabilidad permanente del controlador Broadcom. ORGM necesitaría WPA2-AES/CCMP sin
WPA1/TKIP en el AP para eliminar esa negociación; no se cambió desde esta tarea.

Aplicación final `188a69777ca7adf1f0a98d8346cffad9c34403b2`; generación 72,
`/nix/store/23ig6xyxw26dan1qwgj52wpsplwvb3l9-nixos-system-jarq-jarq-multimedia`.
Se amplió el área de la barra para el botón adicional y se verificó por IPC que
su último control queda dentro de la región pulsable. `require-sigs=true` se
comprobó en Jarq. YouTube por HTTPS como media y home.or-gm.com respondieron 200.
Se cancelaron los temporizadores de reversión después de las comprobaciones.
La aplicación del sistema no reinició el equipo ni cerró las fuentes abiertas;
YouTube estaba en primer plano al terminar. Fuentes exactas archivadas en
`~/.local/state/orgm-multimedia/20261201-wifi/source` y, en Jarq,
`~/Hobby/nixos-multimedia-wifi-20261201`.
