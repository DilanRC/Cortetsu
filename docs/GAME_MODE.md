# Modo juego

`services/GameMode.qml` es el modo juego visual de Cortetsu. Lo aplica
`cortetsu-gamemode`, que habla con el Hyprland en ejecución.

## Qué cambia

| Opción | En modo juego |
|---|---|
| `animations:enabled` | `false` |
| `decoration:shadow:enabled`, `decoration:blur:enabled` | `false` |
| `general:gaps_in`, `general:gaps_out` | `0` |
| `general:border_size` | `1` |
| `decoration:rounding` | `0` |
| `general:allow_tearing` | sin cambios; `true` solo con la opción de tearing |

La opción está en **Ajustes → Contextos → Durante un juego → Mostrar cada
fotograma sin esperar (tearing)**, apagada de serie (`gameTearing` en
`preferences.json`). La lee `cortetsu-gamemode` al activarse, así que vale igual
para el botón y para las reglas automáticas, y un cambio cuenta desde la
siguiente activación. No viaja con la sincronización de ajustes, porque su coste
depende del equipo.

Está aparte por su coste: el 2026-12-26, en el menú de Silksong a 1080p sobre la
RTX 3050 y con el panel en la AMD, el tearing bajó de 604 a 445 FPS (-26 %) y el
resto del modo juego se quedó en 609. El retardo no se ha medido.

`allow_tearing` no hace que todo el escritorio tenga tearing. Solo permite que
lo use una ventana con la regla `immediate`, y en `rules.lua` esa regla solo la
tienen las ventanas con la etiqueta de juego.

No toca Feral GameMode (`gamemoded`), los perfiles de energía ni la GPU que
elige cada juego.

## Estados

`cortetsu-gamemode` guarda una transacción en
`$XDG_RUNTIME_DIR/cortetsu-gamemode-<HYPRLAND_INSTANCE_SIGNATURE>.json`
(escritura atómica, un `flock` para todas las órdenes). Sin archivo, el estado
es `INACTIVE`.

| Estado | Significado |
|---|---|
| `INACTIVE` | Desactivado; no hay nada que restaurar |
| `APPLYING` | Originales guardados; valores de juego aún sin verificar |
| `ACTIVE` | Valores de juego escritos y releídos con `hyprctl getoption` |
| `RESTORING` | Devolviendo los originales |
| `RECOVERY_REQUIRED` | Una reversión o restauración no se pudo confirmar; los originales se conservan |
| `UNKNOWN` | Solo informativo: archivo ilegible o Hyprland no responde. No se borra nada |

Con `UNKNOWN` por archivo ilegible, el helper rechaza toda orden. Comprueba
las opciones a mano (paso 1 de la prueba física) y, si son las tuyas, borra
`$XDG_RUNTIME_DIR/cortetsu-gamemode-$HYPRLAND_INSTANCE_SIGNATURE.json`.

Cada orden imprime `{"state", "enabled", "ok", "error", "changed"}`. `enabled` es
`true` solo en `ACTIVE`; la existencia del archivo no basta.

`changed` lista las opciones que ya no tienen el valor que escribió el modo, porque
las cambió una recarga de Hyprland, un script o Ajustes. Se calcula en cada
respuesta con el modo activo, también en un `enable` repetido. Cortetsu lo dice y no
lo corrige: el Hub muestra «Opciones modificadas» y Hardware → Gaming nombra cuáles.
El shell vuelve a comparar al recargar Hyprland, al volver de la suspensión y al
abrir Gaming; no hay sondeo. Para poner otra vez los valores de juego, desactiva y
activa. Si Hyprland no responde, el estado es `UNKNOWN` y se lee «No se pudo
comprobar», sin aviso de que el modo se apagó.

| Orden | Estado | Resultado |
|---|---|---|
| `enable` | `INACTIVE` | Guarda los originales, aplica y relee. Si algo falla, revierte: `INACTIVE` con el error, o `RECOVERY_REQUIRED` si la reversión tampoco se confirma |
| `enable` | `ACTIVE` | No escribe; conserva la primera instantánea y compara |
| `enable` | pendiente | Error; no toca la instantánea |
| `disable` | `ACTIVE` o pendiente | Restaura y relee |
| `disable` | `INACTIVE` | Nada |
| `recover` | `APPLYING`, `RESTORING` interrumpidos o `RECOVERY_REQUIRED` | Restaura y relee |
| `recover` | `ACTIVE` o `INACTIVE` | Nada (a diferencia de `disable`, nunca apaga un modo activo) |
| `status` | cualquiera | Solo lectura |

Al restaurar, una opción vuelve a su original solo si todavía tiene el valor de
juego. Si se cambió desde Ajustes mientras el modo estaba activo, se conserva.
La misma regla sirve para desactivar, para revertir una aplicación parcial y
para recuperar. Nunca se usa `hyprctl reload`.

- **Reinicio o recarga del shell:** `GameMode.qml` pregunta `status` y muestra
  lo que diga el helper; no vuelve a aplicar nada.
- **Fallo del shell o del helper a mitad:** la transacción queda en
  `APPLYING` o `RESTORING`; el shell lo muestra como error y el botón restaura.
- **Reinicio de Hyprland o del equipo:** la instancia es otra (o el directorio
  de ejecución se vacía) y el modo empieza desactivado.

En la interfaz, el botón muestra «Aplicando…» mientras corre el helper, nunca
«activado» antes de la confirmación, y en un estado pendiente pide restaurar.
Desde terminal: `cortetsu shell ipc gameMode status` y
`cortetsu shell ipc gameMode recover`.

## Pruebas

- `scripts/features/test-gamemode-helper.py` (CI): máquina de estados con un
  `hyprctl` falso que falla entero, a medias, al leer o al restaurar; también
  el backend `--keyword` (hyprlang).
- `scripts/features/test-gamemode-runtime.py` (local, Hyprland anidado; el
  gemelo real del anterior): compara
  el valor vivo de todas las opciones (`hyprctl descriptions`) antes de activar
  y después de desactivar, provoca fallos parciales reales del `eval`, carreras
  entre helpers, reinicio y recarga del shell, y comprueba el botón QML con el
  helper real.

## Prueba física pendiente (PENDING_PHYSICAL)

Con la versión nueva desplegada, en **Core Keeper**:

1. Guarda las opciones actuales:
   `for o in animations:enabled decoration:blur:enabled decoration:shadow:enabled general:border_size general:gaps_in general:gaps_out decoration:rounding general:allow_tearing; do hyprctl getoption $o; done > /tmp/gm-antes.txt`
2. Activa el modo juego (botón «Activar modo juego» del panel de acciones, o
   `cortetsu shell ipc gameMode enable`) y abre Core Keeper.
3. Comprueba foco, cursor, estabilidad visual, rendimiento aparente y que no
   hay tearing fuera de la ventana del juego.
4. Sal del juego y desactiva el modo juego.
5. Repite el paso 1 en `/tmp/gm-despues.txt` y compara con
   `diff /tmp/gm-antes.txt /tmp/gm-despues.txt` (sin diferencias). Animaciones,
   blur, sombras, bordes y huecos deben verse como antes.
6. Activa y desactiva varias veces seguidas; al final
   `cortetsu shell ipc gameMode status` debe decir `INACTIVE` y el paso 5 seguir
   sin diferencias.


## Gaming en el Centro de Hardware

La pestaña **Gaming** muestra las ventanas que Hyprland identifica con una
clase de Steam `steam_app_<id>`, además de la temperatura, el estado y la
potencia que reporten los sensores de cada GPU. Al salir de Gaming,
Cortetsu restaura los ajustes que el perfil cambió y que el usuario no haya
editado desde entonces.

En **Ajustes → Aplicaciones y servicios → Contextos**, se puede activar
Gaming automático para ventanas de Steam en pantalla completa. Es posible
limitarlo a IDs concretos, como `230410` para Warframe. Gaming tiene prioridad
sobre el cambio a Batería. Los cambios se aplican tras 2,5 segundos de
estabilidad. Un cambio manual pausa las reglas hasta pulsar **Reanudar**.

Si tienes un registro CSV de MangoHud, indica su ruta en la pestaña para
consultar el número de muestras, el promedio de FPS muestreados y el
percentil 95 de frametime. La lectura es local y admite archivos de hasta
8 MiB. Puedes usar el registro para medir cada juego con la GPU que ya tenga
configurada.

### Resumen de la partida

**Ajustes → Contextos → Durante un juego → Decir cómo fue la partida**, apagado de
serie. Al cerrar un juego abierto con MangoHud, un aviso dice los FPS medios, el
1 % peor, la temperatura de la GPU y la diferencia con la vez anterior del mismo
juego. Las últimas partidas quedan en **Hardware → Gaming**.

Al encenderlo, `cortetsu-hardware-probe --games connect` añade un bloque marcado a
`~/.config/MangoHud/MangoHud.conf`, solo con lo que falte: `output_folder`,
`autostart_log=1` y `log_interval=100`. Al apagarlo se quita y el archivo queda byte
a byte como estaba. Si ya tenías tu carpeta de registros, se usa la tuya.

- El 1 % peor es 1000 entre el percentil 99 del frametime, como en MangoHud. Con menos
  de 100 muestras no se dice.
- Cada partida guarda cómo se jugó: tamaño de la ventana, límite de FPS, perfil de
  energía y si había cargador, leídos una vez a los 10 segundos. Dos partidas se
  comparan solo si coinciden; si no, el aviso dice qué cambió y no da diferencia.
- El ayudante arranca con el juego, duerme hasta que termina y se va. Sin juego no
  queda ningún proceso.
- Se guardan 100 partidas en `~/.local/state/cortetsu/games/history.json` y los
  10 últimos registros propios. Las de menos de un minuto no cuentan.
- Si vuelves a una versión anterior o restauras tus ajustes con la función encendida, el
  bloque se queda en `MangoHud.conf`; `cortetsu-hardware-probe --games disconnect` lo quita.
- **Límite:** sin MangoHud no hay registro, y se muestrea una vez cada 100 ms: un
  tirón más corto puede no salir.

### Una grabación que se corta

Si el grabador termina sin que nadie se lo pida (se va la pantalla, se llena el disco),
Cortetsu guarda lo que haya y no dice la causa, porque el grabador tampoco la da. Con el archivo cerrado avisa «La grabación
terminó sola». Sin el índice que necesita un reproductor, el archivo se llama
`recording_…_incompleta.mp4`, el aviso lo dice y no se copia al portapapeles.

La orden de parar lleva la grabación que se ve (`--session=PID-INICIO`): si esa ya terminó
y hay otra en marcha, no la toca. Puedes empezar y parar desde el Hub, el centro de control
o el atajo: hay un final y un aviso.

- **Límite:** si se retira lo que graba y el grabador sigue vivo, no hay señal que lo diga.
  La grabación sigue en el Hub hasta que la pares, con lo que se haya escrito.

### Guardar los últimos 30 segundos

**Ajustes → Contextos → Durante un juego → Poder guardar los últimos 30 segundos**,
apagado de serie. Con un juego de Steam a pantalla completa, `SUPER+ALT+P` escribe lo
que acaba de pasar en la carpeta de grabaciones y un aviso dice el archivo.

- Solo graba con el juego a la vista, en memoria. Al cambiar de escritorio, salir de
  pantalla completa o cerrar el juego se detiene y lo que tenía se pierde.
- Graba el monitor entero, con los avisos que salgan encima y el sonido del equipo.
  Nunca el micrófono. Las [ventanas privadas](SCREENSHARE.md#ventanas-privadas)
  también salen si están en ese monitor.
- La tarjeta que dibuja el monitor es la que codifica: 60 imágenes por segundo en la
  pantalla del portátil (AMD) y 30 en las que cuelgan de la NVIDIA, donde corre el juego.
- **Límite:** un juego sin clase `steam_app_<id>` no lo activa.

Lo que cuesta, medido el 2026-12-24 con la GPU al 100 % (vkmark a 4K, unos 85 FPS) y
tramos alternos de 9 s con y sin búfer:

| Monitor | FPS | Memoria del búfer |
| --- | --- | --- |
| HDMI (NVIDIA), 60 imágenes/s | −4,4 % ±0,4 | 364 MiB |
| HDMI (NVIDIA), 30 imágenes/s, lo que se usa | −1,7 % ±0,3 (52 pares) | sin medir |
| Portátil (AMD), 60 imágenes/s | sin pérdida medible | 157 MiB |

No se ha medido con un juego comercial: vkmark no carga la CPU ni el disco como uno.
