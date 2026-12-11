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
- 32–34: capas e iconos.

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

## Orden de trabajo

Primero lo que corre siempre (1, 2, 16, 7, 19, 20), luego lo que más cuesta con
una superficie abierta (3, 4, 5, 8, 9, 11), y por último la higiene. Cada cambio
lleva su regresión. La medición se hace con la línea base de
[qml-next-f1-auditoria.md](qml-next-f1-auditoria.md#para-la-fase-2): CPU del
shell, wakeups, PSS, iGPU con un espacio de trabajo vacío, NVIDIA dormida y
procesos lanzados en 60 s de reposo.
