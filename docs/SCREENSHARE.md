# Compartir pantalla

xdg-desktop-portal-hyprland 1.4.1 lee `~/.config/hypr/xdph.conf`
(gestionado: `dotfiles/home/.config/hypr/xdph.conf`):

```
screencopy {
    custom_picker_binary = cortetsu-share-picker
    allow_token_by_default = true
}
```

Nombres verificados en el binario de xdph 1.4.1 (`screencopy:custom_picker_binary`,
`screencopy:allow_token_by_default`).

## Flujo

1. xdph ejecuta `cortetsu-share-picker` con `XDPH_WINDOW_SHARING_LIST`
   (`{handle}[HC>]{clase}[HT>]{título}[HE>]{dirección}[HA>]…`).
2. El helper (`desktop-runtime-rs/src/sharepicker.rs`) abre un socket 0600 en
   `$XDG_RUNTIME_DIR/cortetsu/` y llama a
   `qs -p ~/.config/quickshell/cortetsu/current ipc call screenshare request <socket> <token>`
   (plazo: 5 s).
3. `modules/screenshare/ScreenShare.qml` conecta, recibe
   `{"token", "windows": [...]}` y abre `ScreenSharePicker` en la pantalla enfocada.
4. La respuesta es una línea JSON (`screen`, `window`, `region` o `cancel`) con el
   token. El helper valida que nombre algo ofrecido y escribe
   `[SELECTION]<r>/screen:DP-1`, `window:<handle>` o `region:<salida>@x,y,w,h`.
5. Cancelar, un token distinto o 60 s sin respuesta: código ≠ 0 y sin salida.
   Sin shell (la llamada IPC falla, se cuelga o `qs` imprime `Target not found.`
   con código 0): `exec hyprland-share-picker`.

Cada petición pregunta. xdph no dice al selector qué aplicación pide, así que
ninguna elección anterior responde a otra petición, ni con la misma ventana ni
segundos después. Hasta la 6.0 la última elección se reutilizaba 15 s y otra
aplicación podía heredarla; el archivo que quedara de entonces se borra sin leerlo.
Coste: Chrome y Electron piden dos veces por una compartición y ahora se ven los dos
diálogos. El segundo lo dice («Otra petición…») si llega antes de 15 s.

Lo que se cierra mientras eliges sigue en su sitio, apagado y con «Ya no está
disponible»: quitarlo movería las demás bajo la tecla que ya estabas pulsando. Ni la
ventana cerrada ni la pantalla desconectada se pueden compartir; el selector sigue
abierto para elegir otra.

«Dejar que el portal recuerde esta elección» (Alt+R) añade la marca `r`: xdph emite un token de
restauración para quien hizo la petición y Chromium/Electron no vuelven a preguntar
al presentarlo. Una app que no pide restaurar ignora la marca. Ese token es del
portal; Cortetsu no guarda ninguno.

## Ventanas privadas

Ajustes › Apariencia › Ventanas › «Ventanas privadas» lista las aplicaciones abiertas y
las ya marcadas. Una marcada sale en negro para quien vea tu pantalla.

- La lista es `privateApps` en `preferences.json` (clases de ventana, vacía de fábrica).
  `hyprland.lua` la convierte en reglas `no_screen_share`; no hay ningún proceso.
- La clase se compara entera y literal: marcar `org.app` no oculta `org.app2`.
- Si `preferences.json` se rompe al editarlo a mano, la lista se sigue leyendo del texto.
- Si Hyprland rechaza el cambio, la fila lo dice, porque la ventana se seguiría viendo.
- También sale en negro en tus capturas, y «Leer» no puede leerla. Overview, Alt+Tab, las
  vistas del Hub y este selector enseñan su icono y «Ventana privada» en vez del título;
  el launcher la ofrece solo por su aplicación. Con la lista en uso, una ventana que aún
  no ha dicho de qué aplicación es se trata como privada.
- En el bloqueo, un reproductor marcado suena sin decir qué. Con la sesión bloqueada no
  se descargan carátulas ni letras nuevas.

**Límite:** la grabadora de Cortetsu lee la imagen que va al monitor (KMS), antes de que
Hyprland tape nada: esas ventanas sí quedan grabadas.

Los avisos se callan aparte: Ajustes › Automatización › «Notificaciones automáticas»
activa No molestar mientras compartes.

## Con la sesión bloqueada

Al bloquear, la petición que tuvieras abierta se cancela y las que lleguen se rechazan: la
aplicación tiene que volver a pedirlo. El recorte de pantalla a medias también se cierra, y
una captura que esperaba en su tarjeta vuelve al desbloquear.

## Teclado

1–9 comparte el elemento N; flechas mueven; Enter comparte; Tab / Shift+Tab
cambian entre Pantallas, Ventanas y Región; Alt+R; Escape cancela.

## Pruebas

- `cargo test --test share_picker` (selección, dos peticiones seguidas, cancelación, reserva, timeout, IPC colgada).
- `cortetsu/ScreenShareFixture.qml` (protocolo QML real con `SocketServer`, una ventana que se cierra mientras eliges y el bloqueo con peticiones abiertas).
- `scripts/features/test-private-windows-nested.py`: comparte una salida con el portal
  real y mira los píxeles antes de marcar, después y al desmarcar.
- `scripts/features/test-cortetsu-screenshare-runtime.py` (teclado y estados;
  `CORTETSU_RENDER_DIR` guarda PNG).

## Pendiente físico

Latencia de apertura y token con Legcord/Discord, Chromium y OBS reales. La
región se envía en coordenadas lógicas relativas a la salida; falta comprobarla
en un monitor con escala ≠ 1.
