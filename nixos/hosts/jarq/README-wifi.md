# Wi-Fi de Jarq multimedia

El botón Wi-Fi abre `nmtui connect` dentro de Kitty, en pantalla completa. Es la
interfaz de NetworkManager para activar/desactivar conexiones, elegir una red y
solicitar su clave. Usa Tab, flechas y Enter (también desde el teclado táctil).
Cerrar la ventana vuelve a las aplicaciones sin desconectar la red. Desactivar
Wi-Fi desde nmtui sí puede cortar el mando y SSH; se reconecta desde la laptop.

No se utiliza el antiguo selector QML ni se pasan contraseñas al launcher. La
sesión `media` puede editar los perfiles de NetworkManager sin un agente Polkit,
incluidos los perfiles del sistema necesarios para conectar desde el arranque;
esto no concede sudo. Los secretos permanecen en los archivos privados de NM.

Se conserva el controlador/kernel instalado. La aleatorización de MAC al buscar
está desactivada y se usa la MAC física y ahorro de energía desactivado. Un servicio
al arrancar normaliza esos metadatos en perfiles Wi-Fi existentes, sin activar ni
desactivar redes ni copiar sus secretos. ARCH tiene prioridad 100; ORGM/ORGM5G, 0.
Los reintentos automáticos son ilimitados; una desconexión manual sigue siendo una
desconexión de NetworkManager, sin watchdog que la revierta.

El 2026-12-01 se observaron caídas al renovar GTK TKIP y rechazos de asociación en
ORGM (WPA/WPA2 mixto). ARCH anuncia WPA2 con CCMP, mayor señal y usa el mismo LAN.
La prueba en ARCH conservó 10.0.0.98, gateway 10.0.0.1, Internet y DNS; negoció
PTK=CCMP GTK=CCMP. Es evidencia favorable, no garantía sobre futuras caídas del
controlador Broadcom. La corrección del AP ORGM sería WPA2-AES/CCMP sin WPA1/TKIP;
no se cambió su configuración desde esta tarea.
