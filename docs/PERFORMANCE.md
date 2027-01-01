# Cortetsu performance contract

Cortetsu optimiza experiencia percibida y trabajo real, no números aislados.

## Presupuestos

- shell idle: sin subprocesses recurrentes de alta frecuencia;
- módulos cerrados: sin polling periódico salvo servicios compartidos del upstream;
- apertura de overlay: objetivo < 120 ms hasta primer frame útil en hardware objetivo;
- hover/toggle: respuesta visual inmediata, animación breve;
- imágenes: carga asíncrona, tamaños de decodificación acotados y prefetch limitado;
- telemetría: una fuente compartida por métrica siempre que exista API nativa;
- QML: ningún `sh -c`; acciones externas explícitas y auditables;
- runtime: promoción y rollback atómicos.

## Política de timers

Un `Timer` repetitivo debe cumplir al menos una condición:

1. sólo corre mientras la superficie que consume el dato está visible;
2. representa tiempo real visible al usuario (por ejemplo Pomodoro activo);
3. no existe una señal/evento nativo equivalente.

Debounce y timers one-shot no se consideran polling.

El movimiento ambiente (el cielo del bloqueo, el visualizador) usa un solo reloj
de baja frecuencia, no una animación por elemento: cada animación repinta al
refresco del panel (144 Hz) por un desplazamiento de menos de un píxel. Ese reloj
se detiene con la superficie oculta o las salidas apagadas (`CortetsuHypr.idleDpmsOff`).

Una petición HTTP que otra supera se cancela (`Requests.cancel`), no solo se ignora.

## Prioridad de backends

1. señales/modelos nativos de Caelestia/Qt ya disponibles;
2. D-Bus/IPC/eventos del sistema;
3. helpers Cortetsu especializados;
4. polling únicamente como fallback medido.

Caelestia 2.4 ya ofrece servicios C++ para CPU, memoria, GPU, red, PipeWire y sensores. Cortetsu debe reutilizarlos antes de duplicar telemetría.

## Medición

Antes de una release mayor se registran:

- tiempo de arranque del shell;
- RSS estable tras idle;
- CPU idle;
- latencia de apertura/cierre de Bottom Hub y overlays;
- número de procesos externos lanzados durante 60 s de idle;
- errores/warnings QML;
- 40 ciclos consecutivos de apertura/cierre para superficies críticas.

Una optimización no se acepta si reduce un benchmark pero empeora interacción, estabilidad o mantenibilidad.

## Residentes medidos (ciclo 2, fase 2)

Medición: cgroup `CPUUsageNSec` en unidades transitorias de 60 s con HOME
aislado, mismo `/proc` y los mismos archivos de wallpaper y perfil que la sesión.

| Residente | Antes | Después | Qué cambió |
|---|---|---|---|
| `cortetsu-wallpaper-color-daemon` | 1028 ms/min, ~7 procesos cada 2 s | 218 ms/min, 0 procesos en reposo | Python en un solo proceso: lee `/proc` y hace `stat` sin lanzar `pgrep`/`jq`/`sha256sum`. Mismo hash que la versión bash, así que actualizar no recolorea. RSS 3,7 → 8 MB. |
| `cortetsu-power-auto` | 1249 ms/min, 15 `powerprofilesctl` por minuto | 150 ms/min, 1 llamada | Sólo pregunta a power-profiles-daemon cuando cambia el perfil que pide la regla, o hasta verificarlo. Un perfil elegido a mano, o puesto por otra herramienta o por power-profiles-daemon al reiniciarse, se respeta hasta la siguiente transición AC/batería o cambio de configuración; antes se revertía cada 4 s. `power-auto-control status` lee el perfil vivo. |

Ambos siguen sondeando (2 s y `poll_seconds`): arrancar o parar Wallpaper
Engine no emite eventos sin una dependencia nueva, y leer
`/sys/class/power_supply` en proceso cuesta menos que mantener un monitor
D-Bus residente. El sondeo también recupera lo que un evento perdido no traería
tras reanudar.

El shell en reposo no lanza procesos durante 30 s de muestreo del cgroup
`cortetsu-shell.service`; sus timers ya dependen de visibilidad.

### Tests anidados y la dGPU

Un Hyprland anidado despertaba la NVIDIA por dos vías: glvnd/Vulkan cargando el
vendor NVIDIA, y el propio Hyprland ejecutando `lspci -vnn` al arrancar para su
log. `scripts/integration/nested_gpu.py` fuerza Mesa y antepone un `lspci` vacío
sólo para el compositor. Muestreando `power/runtime_status` cada 250 ms, el test
de inactividad pasó de ~52 % de muestras activas a 0, y los cinco tests anidados
quedan en 0.

## Revisión 2.1 (2026-11-02)

Sesión real, eDP-1 1920×1080 a 144 Hz en la Radeon, HDMI desconectado,
superficies cerradas. CPU: `usage_usec` del cgroup `cortetsu-shell.service`
durante 60 s; procesos nuevos: muestreo de `cgroup.procs` cada 0,2 s; PSS de
`/proc/<pid>/smaps_rollup`.

| | 2.0 (b285b97) | 2.1 |
|---|---|---|
| PSS de `qs` | 270 MiB | 232 MiB, poco después de `shell reload` |
| Hilos / procesos del servicio | 43 / 9 | 43 / 9 |
| CPU en reposo | 281 ms/min (Bottom Hub oculto) | 381 ms/min (Bottom Hub visible) |
| Procesos lanzados en 60 s | 0 | 0 |

2.1 no añade temporizadores, procesos ni capas; las diferencias se deben al
estado del Bottom Hub y a la recarga, no a los cambios. Los temporizadores
siempre activos siguen siendo de baja frecuencia y sin evento nativo
equivalente: uptime (15 s) y clima (1 h). El de los LED de Bloq Mayús/Num
(sysfs, 1 s) se retiró el 2026-12-21: un atajo que no consume la tecla
(`cortetsu:lockKeys`) avisa al shell. La latencia hasta el primer
fotograma no se midió: el IPC del realm añade ~100 ms por llamada y medirla
exigiría instrumentar el shell.

## Primer fotograma del OSD y del bloqueo (2026-12-04)

Banco: `scripts/features/bench-osd-lock-latency.py`, en un Hyprland anidado con
el shell real (salida headless de 1280×720 a 60 Hz más la ventana `WAYLAND-1`,
Mesa sin NVIDIA, `animations` de Hyprland desactivadas), lanzado con
`scripts/integration/ws2_run.py --workspace N`. Un sondeo que solo existe en la
copia temporal del runtime dispara cada superficie desde dentro del proceso y
sella `Date.now()` en el disparo y en cada `frameSwapped` de la ventana que la
dibuja; la cifra es disparo → primer fotograma enviado, sin el coste de lanzar
`qs ipc` (~100 ms). El bloqueo se sella desde una copia de `LockSurface.qml`.
No se envía ninguna contraseña (PAM no interviene, sin faillock) y nunca se
bloquea la sesión real. Medianas de 10 disparos tras uno de calentamiento
(ms):

| Escenario | Antes | Después |
|---|---|---|
| OSD mini (volumen/brillo), primer fotograma con la cápsula visible | 18,5 | 17,5 |
| OSD completo (`Wrapper.show()`) | 21 | 20 |
| Bloqueo: petición → superficie creada | 90 | 19 |
| Bloqueo: petición → `locked` del compositor | 95 | 20 |
| Bloqueo: petición → primer fotograma (2 salidas) | 295 (247–334) | 83 (71–93) |
| Bloqueo: petición → escena completa | ~300 | 173 (146–189) |

OSD: la ventana `drawers` ya está mapeada y el mini OSD y el panel completo
están construidos con ella (`drawers/Panels.qml`, sin `Loader`), así que el
primer fotograma visible es un vsync de 60 Hz (16,7 ms) más ruido; el fotograma
sellado antes tiene aún opacidad 0 y no cuenta. No hay nada que optimizar, y
volver las superficies perezosas añadiría el coste que hoy no existe. Las
superficies retenidas (`RetainedSurfacesHost`) no entran en este camino: OSD y
Lock no son retenidas. Con un fullscreen la ventana `drawers` se desmapea, pero
el mini OSD no se anuncia entonces (`showMini` lo descarta) y el panel completo
cierra con el fullscreen, por eso no hay camino frío que medir.

Bloqueo: la superficie construía de una vez todo el árbol (cielo con 14
lavados, estrellas en `Canvas`, tarjeta de música, avisos, seis tarjetas de
uso, controles de sesión, y el fondo con `MultiEffect`) antes de pintar nada.
Quitar partes por separado en el banco apenas movía el total (−30 a −80 ms
cada una; sin tarjeta, 50 ms): el coste estaba repartido, no en un punto. Ahora
`LockSurface` espera su primer `frameSwapped` (`firstFrameDone`); hasta
entonces solo existen el fondo sumi, la marca, el reloj y el campo de contraseña,
y el resto (`LockCard` → `Loader lockDecor` asíncrono, cielo, fondo desenfocado
con su efecto) se construye después, entre fotogramas. Las teclas, PAM y la
liberación no dependen de ese resto. Con dos salidas la segunda ya no espera a la
escena entera de la primera. `LockCard` conserva `decorated: true` por defecto,
de modo que los tests offscreen la construyen entera.

Memoria: no se retiene ninguna superficie nueva. RSS del `qs` anidado tras los
disparos de bloqueo (respecto al valor tras el OSD): +82 MiB antes, +55 MiB
después en la misma sesión de prueba (una sola ejecución; el RSS en reposo
varía entre arranques de 400 a 570 MiB, así que solo se compara la diferencia).

Límites de la medición:

- `frameSwapped` es el intercambio del bucle de render de Qt, no la presentación
  del compositor, y espera al frame callback de la salida: en 60 Hz incluye hasta
  ~17 ms de ritmo. El OSD de 17-20 ms es ese suelo.
- Mesa en un anidado no es la Radeon a 144 Hz ni la NVIDIA: las cifras absolutas
  del bloqueo cambiarán en hardware real; la proporción (el árbol se construye
  después del primer fotograma) no.
- Fondo: el anidado usa `assets/wallpaper.webp`, no el PNG real de la sesión;
  el desenfoque sobre un PNG grande sigue sin medirse.
- `lock-decor` sella la primera salida que termina; la segunda llega algo después.

Umbrales de regresión: el banco falla si la mediana del OSD pasa de 60 ms o la
del bloqueo de 200 ms (≈2× lo medido). Se ejecuta en
`scripts/verification/nested-regressions.py`; la decisión se fija sin sesión en
`scripts/features/test-cortetsu-first-frame-contract.py` (static-checks).

## Teclas y movimiento del compositor (2026-12-26)

Hyprland anidado, árboles anterior y nuevo alternados, dos vueltas de cada uno.

**Escribir justo después de SUPER.** Rondas de 10 en que la primera letra fue a la
ventana de debajo, según la espera entre soltar SUPER y la letra:

| Espera | Antes (vuelta 1 / 2) | Ahora (vuelta 1 / 2) |
|---|---|---|
| 20 ms | 10 / 10 | 10 / 9 |
| 30 ms | 10 / 10 | 1 / 1 |
| 40 ms | 10 / 10 | 0 / 0 |
| 60 ms | 0 / 6 | 0 / 0 |

Con doce procesos ocupando la CPU (una vuelta, 24 letras): a 50 ms se perdían 23 y
ahora 6; a 80 ms, 19 y 0. El shell arrancaba un `qs ipc` para hablarse a sí mismo.

**Movimiento del compositor** (`hyprland/animations.lua`). Milisegundos hasta que la
imagen deja de cambiar, medianas de cada vuelta, capturas seguidas de una salida a 60 Hz:

| Acción | Antes | Ahora |
|---|---|---|
| Cambiar de espacio (n=8) | 525 / 518 | 342 / 336 |
| Recolocar ventanas (n=6) | 625 / 584 | 320 / 311 |
| Cerrar una ventana (n=5) | 608 / 639 | 337 / 329 |

La escala de Ajustes sigue multiplicando estas duraciones. `wl-clip-persist` ocupa
unos 6 MiB de RSS en reposo.

## Apertura del launcher (2026-12-30)

Hyprland anidado, salida de 1920x1080 a 144 Hz, mediana de 12 aperturas tras una de
calentamiento, desde que cambia el estado (`test-launcher-window-nested.py`):

| | Antes | Ahora |
|---|---|---|
| Primer fotograma | 24 ms (21–42) | 7 ms (6–10) |
| Opaco al 99 % | 112,5 ms (103–142) | 71 ms (70–95) |

La ventana se construía en cada apertura. Ahora se queda mapeada al cerrar, sin
contenido y sin entrada, y no dibuja (0 fotogramas en 2 s). En una salida con una
ventana a pantalla completa se desmapea, porque una capa Overlay impide que un
juego sea el cliente único del monitor; allí el launcher se abre como antes. En
reposo está en la capa Top y sube a Overlay al abrirse, encima de un diálogo que ya
estuviera abierto. Su menú de clic derecho y sus diálogos se cierran con él. La
animación pasa de `motionSummonMs` (140 ms) a `motionInstantMs` (80 ms); Overview y
el selector Alt+Tab conservan la suya. PSS del shell de prueba con tres salidas: 420
y 453 MiB, una ejecución de cada uno, dentro de lo que varía entre arranques.

## Arranque (2026-12-31)

`bench-realm-shells.py start` con la caché de QML hecha, antes, después y antes otra
vez en el mismo rato, medianas de n=5 (commits `66cd4933` y `7bd2cf35`):

| | Antes | Ahora | Antes, repetido |
| --- | --- | --- | --- |
| Barra a la vista | 709 ms | 581 ms | 716 ms |
| CPU de los primeros 5 s | 1418 ms | 1224 ms | 1441 ms |

Con todo 7.1 (`3bf37f40`) frente a 7.0, n=20 por lado en bloques alternados y con el
equipo en uso: 900 ms de barra frente a 1115 y 1106, y 1708 ms de CPU frente a 2079 y
2057. Las demás medidas, en el [informe](roadmap/7.1/INFORME.md#7-rendimiento).

El perfil (`qmlprofiler`) daba más de la mitad de esa CPU al hilo que carga tipos QML.
Lo que se quitó, por orden de efecto:

- El panel, el calendario, el centro de control y la ficha de ventana se construían al
  arrancar aunque nadie los abriera. Ahora se construyen al abrirse y se conservan.
- Ajustes leía sus 30 páginas para enseñar una. Cada página es un archivo de
  `settings/pages/` y se lee al visitarla; `WarmUp` solo prepara la de inicio.

`WarmUp` compila las superficies cerradas unos segundos después de arrancar. Lo que se
abre antes también queda entero (`test-early-open-nested.py`): en cada `Wrapper.qml` el
contenido se prepara al abrir y otra vez al terminar de cargar. Descartado por ahorrar
poco para el riesgo que trae: reescribir la lectura inicial de `nmcli`, unos 30 ms.

En 7.2 se probó a construir el lanzador y el menú de sesión después de la barra y se retiró:
adelantaba la barra unos 50 ms a cambio de más CPU
([DECISIONES.md](roadmap/7.2/DECISIONES.md#f12-rendimiento-y-tecnología)). El reparto del
arranque por archivo se saca con `scripts/verification/qml-trace.py`.

`test-surface-cycles-nested.py` abre Hardware y Ajustes cien veces, quita la pantalla
con Hardware abierto y recorre veinte veces (tres en 7.1) una carpeta con fondos 4K, rotos y sin
permiso: ningún servicio sigue midiendo, no queda ningún ayudante y la memoria propia no crece
(441 MiB a las 20 vueltas y 437 a las 100; 423, 417 y 421 tras cada recorrido). Cuenta
anónima, compartida suya y swap: el PSS sube unos 15 MiB cuando se cierra otro shell.

## Coste de cada aviso

`bench-realm-shells.py notify` en un realm, CPU del cgroup por aviso
(`notify-send` incluido), mediana de n=3 rondas, 2026-12-21:

| Avisos guardados | Antes | Con guardado incremental | De ello, el shell |
| --- | --- | --- | --- |
| 64 | 58,5 ms | 42,3 ms | 29 ms (antes 44) |
| 300 | sin medir | 47,8 ms | 32 ms |
| 1000 | 192,8 ms | 57,3 ms | 37 ms (antes 139) |

Antes, cada aviso serializaba el historial entero, el ayudante lo comparaba
elemento a elemento y el shell lo interpretaba dos veces. Ahora viaja solo lo
que cambia ([NOTIFICATIONS.md](NOTIFICATIONS.md#state-and-history-file)). El
resto que aún crece, unos 0,016 ms por aviso guardado, es leer el archivo y
calcular su MD5, y reescribirlo entero en el ayudante: el
formato sigue siendo un único array para que una generación anterior lo lea.

Hasta 7.1 el MD5 lo calculaban dos lectores. Cada lectura es una copia del archivo en
memoria (unos 440 KB con mil avisos), y Qt recoge cuando ese texto pasa de un umbral que
fija al arrancar. Según dónde cayera, recogía en uno de cada tres avisos o en todos: 42 o
50 ms por aviso con el mismo código. Desde 7.2 lo calcula uno. Para ver las recogidas:
`qs --log-rules 'qt.qml.gc.allocatorStats=true'`.

## Diagnóstico de Cortetsu

Hardware → Sistema tiene una sección cerrada de serie que muestra la memoria (PSS) del
shell y sus ayudantes, los procesos, qué lecturas están en marcha y cuántas vistas las
piden, las cachés, la latencia de Hyprland y el último aviso del registro sin rutas,
direcciones ni textos. Lee cada 5 s mientras está abierta y para al cerrarla
(`cortetsu-hardware-probe --self PID`: unos 40 ms por lectura). Copiar da el mismo texto
que se ve.

- No reparte la memoria por módulo: Qt no lo permite y sumar tamaños de objetos engaña.
- La presión (PSI) es de todo el equipo y es solo informativa. El shell no cambia nada
  por ella: no hay medida que demuestre que recortar precargas ahorre memoria o latencia.
- Lo que el shell repite, con su motivo, está en
  [work-census.md](architecture/work-census.md); un temporizador nuevo sin motivo hace
  fallar `check-docs.py`.
