# Fase 7 · Tecnología y rendimiento

Evaluación de Qt/QML, Quickshell, Wayland/Hyprland, scene graph, D-Bus, energía y
helpers Rust/Go contra [PERFORMANCE.md](../../PERFORMANCE.md): eventos antes que
polling, cachés acotadas, trabajo asíncrono y cancelable, nada pesado en el hilo
gráfico. Ningún cambio degrada la calidad visual sin medir antes su coste, y no
se añaden dependencias.

## Inventario estático (2026-12-11)

Un recorrido de solo lectura sobre `cortetsu/` (QML y Rust; Go solo en
`protocol/`). Encontró 41 timers repetitivos, de los que unos 10 son fixtures
de pruebas. El impacto se estima como frecuencia × coste × siempre activo.
Cada punto se verifica en la fuente antes de tocarlo.

### Siempre activos, sin superficie visible

| # | Dónde | Qué | Alternativa |
|---|---|---|---|
| 1 | `modules/CortetsuHypr.qml` (timer LED) | 1 s, activo por defecto (`toastCapsLockChanged`), con dos `FileView` de sysfs en `blockLoading` en el hilo gráfico | Lectura asíncrona y solo tras una tecla de bloqueo (bind de Hyprland o tecla vista por el shell) |
| 2 | `services/NotifData.qml` | Un timer de 30 s por notificación, incluidas las restauradas del historial (hasta 2048) | Un solo reloj compartido, o `timeStr` calculado en la vista |
| 16 | `CortetsuNotifications.qml`, `Notifs.qml` | Timers de 1 s que reintentan para siempre mientras falte un archivo de estado (instalación nueva) | Que `notifications dnd ensure` cree los archivos |
| 19 | `CortetsuPolicyBridge.qml` | Snapshot cada 20 s con el puente conectado | Que el coordinador empuje los cambios; keep-alive a 60 s |
| 20 | `services/Orbital.qml` | Heartbeat cada 5 s | Enviar por cambio; liveness a 30–60 s |
| 7 | `desktop-runtime-rs/src/palette.rs` | Daemon de color: bucle de 2 s que recorre `/proc` y calcula sha256 (218 ms/min medidos) | inotify sobre los archivos de fondo; `/proc` solo al cambiar |

### Activos con una superficie abierta, pero caros

| # | Dónde | Qué |
|---|---|---|
| 3 | `hardware-runtime-rs/src/hardware.rs` | Cada tick (1,5 s) lanza `findmnt`, `ip`, `iw`, `lspci` y `nvidia-smi`, lee todo `/proc` aunque pida el top N, y hace fsync del estado |
| 4 | `services/{Cpu,Gpu,NetworkUsage,Storage}.qml` | Un proceso por lectura (`cat /proc/net/dev`, `df`, la sonda) cada 2–5 s con el Dash, el lock o los widgets |
| 5 | `modules/lock/Lock.qml`, `LockCard.qml` | `hyprctl -j devices` cada 2 s y sondas activas con la pantalla bloqueada y apagada (DPMS) |
| 6 | `modules/CortetsuRecorder.qml` | `cortetsu-record status` cada segundo mientras se graba |
| 8 | `services/Notifs.qml`, `CortetsuNotifications.qml` | Cada aviso reescribe y vuelve a leer y parsear el historial completo dos veces, en el hilo gráfico |
| 9 | `modules/overview/Content.qml` | `model:` es un array JS: cada cambio de título recrea todas las `WindowCard` y sus capturas |
| 10 | `modules/wallpaper/Content.qml`, `launcher/WallpaperItem.qml` | Tiles y prefetch recreados en cada giro; un fondo decodificado de forma síncrona |
| 11 | `modules/CortetsuHypr.qml` | Doble consulta de clientes (`refreshToplevels` y `hyprctl -j clients`) por cada ventana abierta o cerrada |

### Medio y bajo

- 12: el historial del sidebar es un Repeater de hasta 100 elementos que se recrea entero.
- 13: miniaturas del portapapeles sin `sourceSize`.
- 14: imagen de la notificación síncrona.
- 15: catálogo de Steam parseado y ordenado en el hilo gráfico y retenido después de cerrar.
- 17: `CortetsuEvolvingMark` mantiene una capa con MultiEffect invisible por cada marca.
- 18: el cielo del lock anima a 60 Hz mientras está bloqueado.
- 21: dos timers de posición sobre el mismo reproductor.
- 22: ordenación del launcher con `localeCompare` en cada cambio.
- 23: `Requests` sin cancelación.
- 24: el visualizador oculto por opacidad sigue a 30 fps.
- 25–28: helpers Rust que esperan a sus hijos o a `accept` con `sleep` de 5–200 ms.
- 31: notificaciones sin tope en memoria.
- 32: `CortetsuWorkspaceDots` y `CortetsuTraySegment` aplican `layer` + `MultiEffect` a cada icono, solo con iconos monocromos (ya condicional y desactivado en el equipo; no se toca).
- 33: `CortetsuGrain` y `CortetsuRoundedImage` mantenían un `Rectangle` de máscara con `layer.enabled: true` permanente por instancia, más un `MultiEffect`. `CortetsuRoundedImage` se usa por baldosa en Wallhaven, Workshop y SteamLibrary.
- 34: los iconos no tenían `asynchronous` ni `sourceSize`; los `image://icon` deben seguir síncronos (KIconLoader). El `GridView` de `AppList` no tenía `reuseItems`.

Ya correcto, no revisar de nuevo: gating por visibilidad de Hardware, Dash, OSD y
pomodoro; `Memory`/`Cpu` con `FileView`; `nmcli monitor` y `dbus-monitor` por
eventos; Loaders que desmontan las superficies grandes; imágenes grandes
asíncronas y con `sourceSize`; `reuseItems` en las galerías; cachés con tope
(salvo `Weather.cachedCities`).

## Primer lote (2026-12-11)

- 2: un solo reloj (`Notifs.timeStrClock`, 30 s, mientras haya avisos) en vez de un timer por aviso. El paso a «1 min» puede retrasarse hasta 30 s.
- 16: `CortetsuRetryTimer` reintenta cada 1, 2, 4 y luego 8 s, no cada segundo para siempre. Se queda en 8 s porque el archivo puede aparecer por algo que hace el usuario (el primer «Limpiar»).
- 7: el daemon de color recuerda el pid del motor y solo recorre `/proc` cada 15 s si no hay motor. Si pierde el motor, lo recorre al momento, porque nunca debe aplicar una paleta estática encima de otro motor. Antes: 330 ms de CPU por minuto.
- 4 (red): `NetworkUsage` lee `/proc/net/dev` con `FileView`, sin lanzar `cat`.
- 17: la marca entrante solo existe durante el cambio de fase.
- 13 y 10: miniaturas del portapapeles con `sourceSize` y fondos del launcher asíncronos. La imagen de los avisos sigue síncrona a propósito: puede ser `image://icon`, y KIconLoader se cae fuera del hilo gráfico.
- 9: las tarjetas del Overview usan `ScriptModel`, así que un cambio de título ya no las recrea ni reinicia sus capturas.

Evaluados y sin cambios:
- 1: el LED se lee de sysfs, que no se bloquea y cuesta microsegundos.
- 19 y 20: un mensaje por socket cada 5 o 20 s. Cuesta poco y forma parte del contrato de liveness con el supervisor.

## Segundo lote (2026-12-16)

- 3: `cortetsu-hardware-probe` es un proceso por tick (1,5 s).
  - Procesos externos: ya no lanza `findmnt` (el dispositivo raíz sale de `/proc/self/mountinfo`) ni `lspci` (el nombre de la GPU AMD se pide una vez por sesión y se guarda junto al estado, en `XDG_RUNTIME_DIR`). `ip` e `iw` se repiten cada 10 s, no cada tick, y al instante si cambia la interfaz; la señal Wi-Fi tarda hasta 10 s en refrescarse. El nombre PCI de NVIDIA deja de leerse de `pci.ids` (1,5 MB) en cada tick.
  - Procesos del sistema: con `--top-processes N` solo se leen `comm`, `cmdline` y el propietario de las N filas devueltas. El corte es por CPU, RSS y PID, así que un empate masivo no obliga a leer cientos de filas, y una fila que muere entre el escaneo y la lectura la repone el siguiente candidato. El nombre solo ordena las N elegidas. `stat` y `statm` se leen de todos: hacen falta para el orden y para los contadores del siguiente tick.
  - Estado: se escribe sin fsync, porque vive en tmpfs y cambia en cada tick. La NVIDIA dormida ya estaba protegida (`power/runtime_status` antes de `nvidia-smi`, regresión existente); no cambió.
  - Medido en esta máquina (30 ticks, `--top-processes 8`, NVIDIA suspendida, 474 procesos): de 120 procesos lanzados (30 × findmnt, ip, iw, lspci) a 0; CPU del probe más sus hijos, de 1,80 s a 0,72 s (usuario + sistema); de 67 ms a 23 ms de reloj por tick.
- 5: `Lock.qml` ya no ejecuta `hyprctl -j devices` cada 2 s. Lee al bloquear, 150 ms después de una tecla en la superficie (Bloq Mayús, Bloq Num y el cambio de distribución son teclas), con el evento `activelayout` y al volver las salidas de DPMS. `CortetsuHypr.idleDpmsOff` recuerda que el shell apagó las salidas (`setDpms`, la acción de inactividad); mientras es cierto, `LockCard` suelta Cpu, Gpu, Memoria, Disco y Red (`ServiceUse`) y se ignora `activelayout`. Una tecla en el bloqueo lo repone a falso mediante `markOutputsLit()`. Si llega un cambio mientras `hyprctl` corre, la sonda se repite al terminar. Una pantalla apagada por otro medio se ve como encendida: el comportamiento anterior. Sin medir en vivo: bloquear está prohibido en la sesión real. La diferencia es de diseño: de 0,5 `hyprctl` por segundo a cero en reposo.
- 8: el historial se parseaba dos veces en `Notifs` por aviso: la respuesta verificada de `cortetsu-notifications merge` y, tras salir el proceso, el archivo que acababa de escribir. Ahora `Notifs` recuerda el texto al que corresponden sus `savedIds` y no reinterpreta una relectura idéntica. Un cambio externo (por ejemplo un `dismiss` del CLI mientras escribe) cambia el texto y se procesa igual, con la prueba existente. Medido en el banco de `test-notification-history-runtime.py`: de 2 a 1 parseos por aviso en `Notifs` y 1 en `CortetsuNotifications` (sin cambio). El debounce de 300 ms ya existía (`saveTimer`) y agrupa las ráfagas; no se alargó para no retrasar el historial del sidebar.
- 24: `Visualiser` oculto por el auto-ocultado (opacidad 0) ya no se pinta (`visible: opacity > 0`) y sus barras dejan de reevaluarse con cada muestra de 30 Hz. cava sigue en marcha, porque parar y volver a arrancarlo al cambiar de espacio de trabajo retrasaría su aparición. Sin medir (requiere cava y sonido en la sesión real).
- 25–28 (cambiados):
  - `wait_readable` (poll sobre el `listener`) sustituye los `sleep` de 20–50 ms en la espera del redirect OAuth del calendario (hasta 300 s), en `shellprompt` y en `sharepicker`.
  - `common::run` espera a su hijo con pausas de 1 ms que se duplican hasta 50 ms, no cada 10 ms.
  - El ayudante del selector de archivos duerme lo que le queda de su inactividad, no 200 ms en bucle.
  - Por cálculo, de 20–50 despertares por segundo a uno por segundo como máximo en las esperas largas; sin medida de reloj.
- 31: `Notifs` cierra las más antiguas pasadas 2048 avisos vivos (el límite que aceptan el modelo y el propietario). Antes, con 2049 `saveSnapshot` fallaba para siempre con `INVALID_HISTORY` y la lista crecía sin tope. También se aplica tras restaurar el historial al arrancar. `CORTETSU_NOTIFICATION_HISTORY_LIMIT` solo puede bajarlo y existe para la prueba.

Evaluados y sin cambios:
- 11: `clientsProbeDelay` ya agrupa en 40 ms las ráfagas de `openwindow`/`closewindow` y los cambios de `Hyprland.toplevels`. La otra consulta, `Hyprland.refreshToplevels`, es de Quickshell y alimenta los `lastIpcObject`; no se puede sustituir por `hyprctl -j clients`, que es la única fuente de qué ventanas siguen abiertas (Quickshell no retira las cerradas). El segundo `hyprctl` solo aparece si la respuesta de Quickshell llega después de lanzar el primero, cuesta un proceso de unos 10 ms por evento del usuario y sin él se perdería la recuperación de un `openwindow` descartado. Sin medir en vivo.
- 21: los tres temporizadores de posición (`DashMediaPlayer`, `LockMusicCard`, `osd/FullContent`) ya se activan solo con su superficie visible; coinciden dos únicamente si se abren a la vez.
- 22: ordenar 350 aplicaciones con `localeCompare(..., {sensitivity})` cuesta 0,5 ms (medido en el motor JS de Quickshell). Cambiarlo por otra clave alteraría el orden visible.
- 25–28 (restantes, sin cambio): el bloqueo de 5 ms de `hardware-runtime` y los bucles de `system-update`, `rescue`, `keyboards` y `recorder` esperan procesos o archivos de segundos, no corren en reposo.

QA en la Victus (2026-12-16, `892ac0b0` instalado):
- Reposo, 5 × 60 s con un espacio de trabajo vacío visible (`idle-baseline.py`): CPU del shell 114 ms/min (p95 118), 32 wakeups/s, heap propio 192 MiB, 0 procesos lanzados, iGPU 0 %, NVIDIA dormida. Dentro de los umbrales de F0. La línea base daba 99 ms/min, con un rango entre corridas de 99 a 123.
- Probe A/B con `--top-processes 8`, 20 ticks, con contadores en `PATH`: el binario anterior tarda 71 ms por tick y lanza 80 procesos (20 de cada `findmnt`, `ip`, `iw` y `lspci`); el nuevo tarda 24 ms y lanza 3. La NVIDIA siguió suspendida. `cortetsu-hardware-static.json` queda en modo 0600 con los nombres de las dos GPU.
- Con Hardware abierto, 1 × 60 s: 9 procesos lanzados y la NVIDIA dormida. La CPU (3,2 s/min) y los wakeups (513/s) son los de la superficie pintando y no hay cifra anterior con la que compararlos.
- Avisos: una ráfaga de 5 avisos de una app llega entera al historial y al modelo, sin errores en el journal; descartados después por IPC.
- QA física, con clics de `vinput` y con bloqueo real (Dilan desbloquea):
  - El grupo del centro de avisos se pliega y se despliega con clic.
  - En la pila de popups, «+4» despliega los cuatro avisos restantes y cambia a «^».
  - Bloqueo con un DPMS temporal de 30 s:
    - Las dos salidas se apagan y, durante 2 min con la pantalla apagada, el shell no lanza ningún proceso.
    - Al moverse solo el puntero, las salidas vuelven y las sondas de la tarjeta (`--cpu-temp`, GPU) se reanudan a los 4 s, sin tecla. La acción de retorno `dpms-on` del monitor de inactividad pasa por `setDpms(true)` y limpia `idleDpmsOff`, así que la reserva de Thermos A no se cumple con un DPMS del propio shell.
    - `hyprctl -j devices` solo aparece al teclear.
    - Sin pantalla apagada, la tarjeta lee la GPU cada 2–6 s.
  - Con música sonando el DPMS no salta, porque `idleInhibitWhenAudio` lo retiene, y `mpv` cuenta como reproductor. Es el comportamiento previsto.
- Visualizador con `cava` instalado, música local al 10 % y 30 s por medida en el cgroup del shell, con `cava` incluido:
  - A la vista, en un espacio de trabajo vacío: pinta las barras, 18,3 s de CPU por minuto y 3196 wakeups/s.
  - Oculto por auto-hide, con una ventana en mosaico: 2,4 s/min y 279 wakeups/s. `cava` sigue vivo, a propósito.
  - El ahorro de ocultarlo se confirma.
  - A la vista costaba unos 30 % de un núcleo. Medido por proceso: `qs` 16 s/min (hilo principal 6,8, render 3,6) y `cava` 1,8 s/min. La causa era la animación de altura de las 60 barras: cada muestra de 30 Hz arrancaba 60 animaciones y el panel de 144 Hz repintaba a su ritmo. Con movimiento reducido, que deja esa animación a 0 ms, `qs` bajaba a 5,8 s/min.
  - Corregido en `5c158f3a`: las barras siguen las muestras sin animar la altura, y `cava` ya suaviza sus fotogramas. Instalado y medido en vivo: `qs` pasa a 5,6 s/min (hilo principal 3,0, render 0,9) y `cava` sigue en 1,8. La regresión de `test-cortetsu-quality.py` falla si vuelve la animación.

## Tercer lote (2026-12-16)

- 4: `Cpu` y `Storage` siguen lanzando un proceso, pero a menos ritmo. Medido con `test-cortetsu-telemetry-cost-runtime.py` (servicios reales en un Quickshell offscreen, `df` y la sonda con una cuña que cuenta lanzamientos, intervalos a 1/10 durante 4 s, es decir 40 s reales): la temperatura de CPU pasa de 21 a 5 lanzamientos de `--cpu-temp` (2 s → 10 s, separada de la carga, que sigue leyendo `/proc/stat` con `FileView` cada 2 s) y `df` de 9 a 3 (5 s → 15 s). La temperatura de paquete y el espacio libre se mueven en minutos. QML no puede listar `/sys/class/hwmon` (su número cambia entre arranques) ni tiene `statvfs`, y la sonda solo informa de la raíz, así que no hay `FileView` posible sin un helper nuevo.
  - `Gpu` queda como estaba: la sonda decide el fabricante y deja en paz a una NVIDIA dormida. Con la NVIDIA dormida no lanza `nvidia-smi` (`suspended_nvidia_is_reported_without_nvidia_smi`, regresión existente, sin cambio); con la NVIDIA despierta, que es el caso medido aquí, `--gpus` cuesta 30 ms de reloj y 22 ms de CPU por llamada, casi todo `nvidia-smi`. Leer el sysfs de la AMD desde QML solo movería la lectura al hilo gráfico.
- 10: las baldosas de la órbita y la precarga de imágenes eran `Repeater` sobre un array nuevo en cada giro, así que cada giro reconstruía unas 14 baldosas con su capa enmascarada y unas 13 imágenes. Ahora son `ScriptModel` con `objectProp: "path"` (`Orbit.arc` añade `path` a cada elemento) y solo se crea la que entra. Medido con el runtime real de la órbita: de 1 baldosa conservada de 14 tras un giro a todas menos la que entra. Los fondos del launcher y el fondo del escritorio ya eran asíncronos y con `sourceSize`; no queda ningún fondo síncrono. De paso, `test-cortetsu-wallpaper-orbital-runtime.py` estaba roto desde que `SteamLibrary` pregunta `integrationEnabled` (el stub de configuración no lo tenía) y no corría; vuelve a correr.
- 12: el historial guardado del sidebar es un `ScriptModel` con `objectProp: "id"`. Cada aviso reconstruía `shownHistory` con objetos nuevos y, como array, recreaba hasta 100 filas. Medido en `test-cortetsu-sidebar-clear-runtime.py`: con 30 guardados y uno nuevo, de 0 a 30 filas conservadas de 31.
- 14: la imagen de la notificación se decodifica fuera del hilo gráfico si es un archivo o una URL (una captura de 4K ya no frena la llegada del aviso). Todo lo que pasa por `image://` (tema de iconos, datos de imagen) sigue síncrono por KIconLoader. El modo se fija con el `source` vacío y en ese orden (`load()`), no con dos enlaces que podrían asentarse al revés. La regresión cambia la imagen de un archivo a `image://icon` y de vuelta y comprueba `asynchronous` en cada paso.
- 18: el cielo del bloqueo mueve nubes y estrellas con un solo reloj en vez de una animación por elemento (14 nubes y 18 estrellas), que repintaba al refresco del panel (144 Hz) por un movimiento de menos de un píxel por fotograma. Medido offscreen: 62 cambios de `drift` por segundo antes (el ritmo del fotograma), 20 ahora y 0 con las salidas apagadas. Ese reloj es hoy `LockClock` (20 Hz, `interval: 50`), compartido con los anillos y las ondas, y su `running` combina `probesActive`, `live`, `ambientMotion` y el movimiento reducido: ver el anexo más abajo. Sin medir en la sesión real: bloquear está prohibido.
- 23: `Requests.cancel(group)` detiene los `curl` en vuelo de un grupo y no ejecuta sus callbacks. `Weather.reload()` cancela lo que supera su generación; antes el `curl` seguía hasta 20 s y solo se descartaba su respuesta. La guarda por generación se conserva como segunda defensa. `test-cortetsu-requests-cancel-runtime.py` usa el `Requests` real y un `curl` falso: mueren los procesos del grupo cancelado, no corre ningún callback, el otro grupo y la petición rápida no se ven afectados y `pending` queda vacío.
- 32–34 (capas e iconos): el inventario solo conserva el título, así que se auditó lo que cubre. Cambiado: `CortetsuInkPanel` construía su grano (imagen en mosaico, capa de máscara y efecto) aunque `grain` fuese 0; ahora es un `Loader` activo solo con grano. En `LockSky`, que tiene 14 paneles sin grano: de 316 elementos y 14 capas a 204 y 0. El recuento de 316/204 se hizo a mano con un script recursivo sobre los hijos, no queda en ninguna prueba; `test-cortetsu-lock-motion-runtime.py` comprueba las capas (0 sin grano, 1 con él).
- Higiene:
  - `LockMedia.qml` se borró (sin referencias en QML, listas, pruebas ni scripts; la reemplazó `LockMusicCard`).
  - Las seis comprobaciones estáticas que fallaban desde `87937302`: cinco por contratos que el código ya había superado y una por imports.
    - Contratos actualizados a la fuente actual: `test-cortetsu-text-scale` (suelo del `SettingRow` compacto, 44 px, 64 px si no), `eval-cortetsu-system-cluster` (tamaños del Hub desde `HubMetrics`), `test-cortetsu-idle` (bandera `wanted` del inhibidor de sueño), `test-cortetsu-state-boundary` (controladores que solo emiten IPC: `MiniOsdController`, `VariantsController`).
    - Imports: `test-first-party-surface-imports` y su `eval` son una sola causa. `lock/Pam.qml`, `bar/popouts/Content.qml` y `bar/popouts/kblayout/KbLayoutModel.qml` importaban `qs.modules`, `qs.services` y `qs.components` contra la regla de límites locales, y pasan a imports relativos.

Evaluados y sin cambios:
- 15: el catálogo de Steam real (155 entradas, 191 KB) se parsea en 2,6 ms y se ordena en 0,1 ms en el motor JS de Quickshell (1,8 ms con 10 veces más entradas). Quitarlo del hilo gráfico no se notaría. Retenerlo al cerrar es el contrato: Ajustes (portada del fondo activo), las acciones del launcher (títulos) y la siguiente apertura (restaurar el scroll sin reescanear) lo leen.
- 32–34, resto (anterior a la confirmación del detalle original; ver el cuarto bloque de abajo): `Icons.getAppIcon` cuesta de 2 a 14 µs por llamada (medido), así que memoizarlo no compensa la invalidación; los iconos `image://icon` siguen síncronos por KIconLoader y los iconos pequeños del launcher no necesitaban `sourceSize` (revisado después: el último bloque lo añade a los de `WindowCard`); las otras capas (`CortetsuEvolvingMark`, iconos monocromos, fondo del bloqueo, selector de área) son condicionales o solo existen con su superficie abierta, y las máscaras de `WallpaperTile` se crean solo para las baldosas visibles.

### Anexo: QA en vivo del bloqueo y su corrección (2026-12-17)

Con el tercer lote instalado, el bloqueo a la vista costaba 15 s de CPU por minuto (`QSGRenderThread` 3,3, `qs` 2,8, `gl0` 2,1) frente a 0,1 desbloqueado: el cielo ya iba a 20 Hz, pero quedaban más animaciones infinitas que repintaban al refresco del panel (144 Hz más 60 en la HDMI) y que no se paraban con `idleDpmsOff`.
- `LockBlackHole`: tres `RotationAnimation` (anillos de 34, 56 y 90 s por vuelta, el triple con música).
- `LockUsageCard`: una `NumberAnimation` de 4 s por tarjeta, hasta seis a la vez, sobre una altura que relayouta el relleno.
- Corrección: `LockClock` es el único reloj lento del bloqueo (20 Hz, tiempo real acumulado, con tope por tick). `LockCard` lo tiene parado con `probesActive` (visible y sin DPMS apagado), con una vista previa deshabilitada y con movimiento reducido, y retoma donde estaba. El cielo, los anillos y las ondas lo leen (`clockMs`) y no tienen animación propia. Los anillos acumulan un `turn` con su velocidad: la música lo triplica sin salto. La onda solo existe en una tarjeta ni vacía ni llena; las demás no enlazan nada.
- `test-cortetsu-lock-motion-runtime.py` (sustituye al del cielo) usa el `LockCard` real offscreen y cuenta cambios por segundo del `drift` del cielo, la rotación de un anillo y la onda de una tarjeta: con el código anterior un anillo cambiaba 62 veces por segundo y la prueba falla; ahora 20 los tres, 0 con `idleDpmsOff` y con movimiento reducido, se reanudan al volver las salidas, y con música el `turn` corre 3,0 veces el reloj. Mantiene la comprobación del grano (0 capas en el cielo).
- Coste de un `LockCard` completo de 1920x1080 offscreen, CPU por proceso (el render offscreen no está limitado por el refresco, así que la cifra absoluta no se traslada a la GPU, la proporción sí): a la vista, 18 a 38 s/min antes (dos corridas, mucho ruido) y 10,5 después; con las salidas apagadas, 13,6 antes y 0,12 después; con movimiento reducido, 0,18. Por hilo, todo el coste está en el hilo principal (`quickshell`), y lo que queda a la vista es el repintado de 20 Hz, no otra animación.
- QA física en la Victus (2026-12-17, `1dabfdc9` instalado, bloqueo real y desbloqueo por Dilan, 60 s con el bloqueo a la vista en eDP-1 a 144 Hz y HDMI a 60): el shell gasta 5,6 s/min (`qs` 1,6 y los dos `QSGRenderThread` 0,9 cada uno) frente a 15 s/min antes; desbloqueado, 0,1. Sin errores en el journal.
- Línea base de reposo con la F7 cerrada (5 × 60 s, WS vacío): 119 ms/min de CPU, 33 wakeups/s, 304 MiB de PSS y 0 procesos lanzados; dentro de los umbrales de F0. La NVIDIA estaba despierta por la salida HDMI (Hyprland y Stremio la tenían abierta), no por el shell.

## Orden de trabajo

Primero lo que corre siempre (1, 2, 16, 7, 19, 20), luego lo que más cuesta con
una superficie abierta (3, 4, 5, 8, 9, 11), y por último la higiene. Cada cambio
lleva su regresión. La medición se hace con la línea base de
[qml-next-f1-auditoria.md](qml-next-f1-auditoria.md#para-la-fase-2): CPU del
shell, wakeups, PSS, iGPU con un espacio de trabajo vacío, NVIDIA dormida y
procesos lanzados en 60 s de reposo.

**F7 cerrada (2026-12-17); el 18 y el resto del bloqueo están medidos en vivo:** todo el inventario está cambiado o evaluado. Los dos seguimientos que quedaban también:
- El cielo del bloqueo se midió en vivo el 2026-12-17 (arriba: de 15 a 5,6 s/min con el bloqueo a la vista a 144 Hz). Repetir solo si cambia el bloqueo.
- `Storage` y `Cpu` ya no lanzan un proceso por lectura (2026-12-20). `cortetsu-hardware-probe` acepta `--watch SEGUNDOS` con `--gpus`, `--cpu-temp` o el nuevo `--disk` (raíz, por `statvfs`): un proceso imprime una línea JSON por periodo y termina cuando su lector se va. `services/WatchProcess.qml` lo aloja mientras alguien mira la lectura y lo relanza a los 5 s si muere; `df` deja de usarse. `test-cortetsu-telemetry-cost-runtime.py` cuenta un lanzamiento por modo durante toda la vista (antes 5 de `--cpu-temp` y 3 de `df` en 40 s reales, y uno de `--gpus` cada 3 s) y ninguno al soltarla.

Línea base de reposo antes y después de ese lote (2026-12-20, 5 × 60 s, `idle-baseline.py`): CPU mediana de 100 a 101 ms/min, despertares de 39,2 a 39,1 por segundo, heap propio igual (246 MiB), PSS de 332 a 341 MiB (páginas de archivo compartidas) y 0 procesos lanzados en ambos casos. En reposo no hay mejora ni regresión: el ahorro es de lanzamientos con una vista abierta. En vivo, las dos sondas del launcher conservan su PID 12 s después y no queda ninguna al cerrarlo.

## 32–34, detalle original (2026-12-17)

- 32: sin cambios, a propósito. Los iconos monocromos de `CortetsuWorkspaceDots` y `CortetsuTraySegment` ya son condicionales y están desactivados en el equipo.
- 33: la máscara de `CortetsuGrain` y `CortetsuRoundedImage` pasa a `layer.enabled: root.visible` y su `MultiEffect` a `visible: root.visible`, así que una instancia oculta (baldosa fuera de la página, panel cerrado) no guarda textura de máscara. No se comparte la máscara: el radio y el tamaño son de cada instancia y compartirla obligaría a un tamaño fijo. Medido con `test-cortetsu-masked-layers-runtime.py` (seis imágenes redondeadas y un grano): capas de máscara con todo oculto 7 antes y 0 ahora; con todo visible 7 antes y 7 ahora. Que la imagen sigue recortada se comprueba por cableado (`maskEnabled`, `maskSource` y radio de la máscara), no por píxeles: offscreen el renderizador por software pinta un `MultiEffect` en negro, también en el código anterior, así que el recorte visual queda sin verificar.
- 34: `reuseItems: true` en el `GridView` de `AppList`. Los delegados no guardan estado propio: todo es enlace a `modelData`, `GridView.isCurrentItem` o la configuración, y el hover es el `containsMouse` del `MouseArea`, que Qt recalcula al ocultarse y volver a mostrarse la celda (sin comprobar con puntero real). Con 80 aplicaciones, recorrer la rejilla hacia abajo, hacia arriba y filtrar construye 173 celdas sin reciclado y 70 con él (`test-cortetsu-launcher-reuse-runtime.py`, que además comprueba tras cada paso que nombre, selección, índice y marca de favorita de cada celda corresponden a su aplicación). Los iconos `image://icon` siguen síncronos. Se añade `sourceSize` a los dos iconos de `WindowCard` del overview (el tamaño dibujado por max(2, devicePixelRatio)); el icono de `LauncherFavourites` ya lo tenía, y los `IconImage` de `AppList` y `LauncherSide` no exponen `sourceSize` (su tamaño implícito ya acota la rasterización).
