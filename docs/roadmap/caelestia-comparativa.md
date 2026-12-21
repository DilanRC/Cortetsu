# Caelestia y Cortetsu: comparación medida

Medido el 2026-12-21 en Agent Realms, uno por shell, con el mismo compositor
(Hyprland headless, 1920×1080, escala 1), el mismo fondo y sin plugins.

| Proyecto | Revisión |
| --- | --- |
| Caelestia shell (`main`) | `392906cbcc7a6c8397f81af1140fb23020f964d7` |
| Caelestia cli (`main`) | `979a5e79299cbd4144f59435c1754093f85f9a8b` |
| Caelestia lib (`main`) | `4b30efa6a40e8e3268d3980a992ffa9aae1a880e` |
| Cortetsu antes | `9275f094a9cbb006a3ada15610bd57305e8fc419` |
| Cortetsu después | `d06d015124775aca0b26166ac59ef0469f3fd88b` |
| Quickshell (ambos) | `quickshell-git 0.3.2.r11.g9b0f339` |

## Conclusión

Caelestia arrancaba antes que Cortetsu en caliente (1050 frente a 1170 ms). Ya
no: con el QML compilado en caché, Cortetsu muestra la barra en 844 ms, un 28 %
menos que antes y un 20 % menos que Caelestia. En frío mejora un 8 %.

- **Caelestia hace mejor:** despierta menos la CPU en reposo (4,4 veces por
  segundo frente a 14) y el coste de un aviso no crece con el historial.
- **Cortetsu hace mejor:** gasta un 63 % menos de CPU en reposo, ocupa entre 3 y
  27 MiB menos según el panel abierto y su CLI responde entre 1,5 y 23 veces
  antes.

## Resultados

Cada celda es mediana / p95, n = 5 salvo la CLI (n = 30).

### Arranque

Milisegundos desde que se lanza `qs` hasta que el compositor muestra la barra,
y CPU de los primeros 5 s.

| | Caliente | CPU, caliente | Frío | Frío, primera vez |
| --- | ---: | ---: | ---: | ---: |
| Cortetsu antes | 1.170 / 1.213 | 1.610 / 1.653 | 3.186 / 3.228 | 3.178 / 3.214 |
| Cortetsu después | 844 / 876 | 1.231 / 1.276 | 2.918 / 3.068 | 4.739 / 5.103 |
| Caelestia | 1.050 / 1.066 | 1.769 / 1.807 | 8.088 / 8.142 | 8.294 / 8.307 |

**Frío** vacía la caché de páginas antes de cada arranque. **Primera vez** borra
además `~/.cache`, y es el único caso en que Cortetsu empeora: compila y escribe
la caché. Caelestia en frío es bimodal (3.143–8.142 ms, desviación 2.221):
unos arranques pierden 5 s antes de cargar. No se identificó la causa y puede ser
propia del realm, así que su mediana en frío no sirve para decidir.

### Reposo

Cinco muestras de 60 s tras 5 minutos de asentamiento.

| | CPU, ms/min | Despertares/s | PSS, MiB | Memoria propia, MiB | Procesos lanzados |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cortetsu antes | 93 / 106 | 14,1 / 14,3 | 413 / 414 | 340 / 340 | 0 / 0 |
| Cortetsu después | 91 / 118 | 14,0 / 14,3 | 400 / 401 | 321 / 321 | 0 / 0 |
| Caelestia | 243 / 246 | 4,4 / 4,5 | 427 / 428 | 322 / 322 | 2 / 3 |

Los despertares de Cortetsu vienen sobre todo de leer cada segundo los LED de
Bloq Mayús y Bloq Num en sysfs. El banco sustituye `dbus-monitor`,
`systemd-inhibit` y `cortetsu-agents` por esperas: en la sesión siguen vivos, pero
sin bus de sistema salen al instante y el shell los relanzaba cada segundo.

### Memoria al abrir paneles

PSS en MiB tras abrir cada panel, y pico de RSS.

| | Reposo | Lanzador | Notificaciones | Panel | Ajustes | Pico de RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Cortetsu después | 411 / 416 | 445 / 457 | 462 / 471 | 475 / 487 | 473 / 479 | 606 / 610 |
| Caelestia | 435 / 436 | 460 / 461 | 465 / 468 | 480 / 483 | 494 / 500 | 682 / 727 |

### Coste por aviso

CPU en ms por aviso, según los avisos ya recibidos.

| | 64 | 300 | 1000 |
| --- | ---: | ---: | ---: |
| Cortetsu después | 46 / 49 | 65 / 69 | 166 / 168 |
| Caelestia | 61 / 68 | 55 / 56 | 54 / 57 |

### CLI

Milisegundos por orden, y llamadas al sistema.

| Orden | Cortetsu | Caelestia | Syscalls |
| --- | ---: | ---: | ---: |
| Ayuda | 9,4 / 10,1 | 30,6 / 34,0 | 1.160 / 1.864 |
| Versión | 10,2 / 11,3 | 53,8 / 57,4 | 1.263 / 3.004 |
| Estado por IPC | 23,4 / 28,0 | 54,3 / 59,9 | 1.181 / 3.099 |
| Alternar por IPC | 23,5 / 26,5 | 53,9 / 59,2 | 1.181 / 3.099 |
| Leer esquema | 4,4 / 5,4 | 30,4 / 33,9 | 542 / 1.887 |
| Cambiar esquema | 4,8 / 5,4 | 112,5 / 120,7 | 551 / 6.363 |
| Leer fondo | 21,8 / 25,4 | 33,2 / 41,0 | 1.181 / 2.381 |
| Cambiar fondo | 7,1 / 11,2 | 123,1 / 172,7 | 928 / 6.821 |

**Qué no dicen estas cifras.** El realm no tiene bus de sistema (UPower,
NetworkManager, BlueZ) ni PipeWire, y el escaneo de fuentes pesa en los dos
arranques en frío. Los valores absolutos no son los de la sesión real; la
diferencia entre shells con el mismo banco sí es comparable. La GPU no se
atribuye a ningún shell: durante la medición Steam y la sesión mantenían
despiertas la iGPU y la NVIDIA.

## Análisis

Rutas de Caelestia relativas a su repositorio `shell` salvo que se diga otra
cosa; las de Cortetsu, a `cortetsu/`.

| Elemento | Caelestia | Cortetsu | Conclusión | ¿Aplica? |
| --- | --- | --- | --- | --- |
| Compilación del QML | Lo compila entero en cada arranque: Quickshell sirve `qs:` y Qt solo guarda en disco lo que carga por `file:` | Igual hasta ahora; el build separa `shell.qml` de `main.qml` y lo carga por `file:` (`platform-rs/src/loader.rs`, `platform-rs/templates/cached-shell.qml`) | Ninguno usaba la caché. La rama `feat/aot-compilation` de Caelestia lo intenta con AOT y sigue sin fusionar | **Implementado** |
| Cantidad de QML | 298 archivos, 42.672 líneas, más 22.488 de C++ en `plugin/` | 508 archivos, 74.359 líneas | Con menos QML por compilar, Caelestia cargaba antes | Cubierto por la caché |
| Paneles | `Loader` activo solo si el panel se ve (`modules/launcher/Wrapper.qml:52`, `modules/dashboard/Wrapper.qml:50`) | Superficies bajo demanda y anfitrión único (`modules/RetainedSurfacesHost.qml`) | Equivalentes; la memoria al abrir paneles es similar | No |
| Servicios al arrancar | Fuerza seis singletons y pide el tiempo (`shell.qml:23-34`) | Crea los que son dueños de un demonio o un IPC (`shell.qml:20-46`) | Equivalentes | No |
| Recarga de archivos | `settings.watchFiles: true` (`shell.qml:20`) | `false` (`shell.qml:21`) | Cortetsu solo recarga cuando se le pide | No |
| CLI | Un binario C++ sobre `caelestia-lib` | Dispatcher Bash más binarios Rust y Go | La reescritura en C++ no la hace más rápida que la de Cortetsu | No |
| Color dinámico | La CLI aplica el tema a las aplicaciones antes de volver | Lo hace un demonio aparte (`cortetsu-wallpaper-color-daemon`) | La orden de Cortetsu vuelve antes; no hacen el mismo trabajo dentro de ella | No |
| Historial de avisos | `NotifStore` en C++ con SQLite; tope de 30 por app y 300 en total (`plugin/src/Caelestia/Models/notifstore.cpp:32-33`) | JSON completo en cada guardado, tope de 2048 (`services/Notifs.qml:25`, `:115`) | Cortetsu gasta menos con 64 avisos y más desde 300 | No, ver descartes |
| Inactividad | Bloquea a los 180 s, apaga a los 300 y suspende a los 600 (`plugin/src/Caelestia/Config/generalconfig.hpp:45-60`) | 15 min por defecto (`modules/IdleMonitors.qml:148`) | Decisión de producto | No |
| CUDA | El proceso del shell carga `libcuda` y crea un hilo suyo | No comprobado con el mismo método | Puede despertar la NVIDIA; no verificado, el realm no expone `/dev/nvidia*` | No |

## Las mismas acciones en los dos

Recorrido por IPC en cada Hyprland: seis avisos de dos aplicaciones, lanzador,
centro de notificaciones, panel y ajustes, con captura de cada paso.

- **Avisos emergentes.** Los dos agrupan por aplicación. Caelestia enseña los
  tres últimos textos de cada grupo; Cortetsu, el último y un «+N».
- **Lanzador.** Caelestia es una lista con búsqueda abajo. Cortetsu añade
  categorías, favoritos, recientes y comandos.
- **Notificaciones.** Caelestia reúne en el mismo lateral grabación, mantener
  despierto e interruptores rápidos. En Cortetsu están en el centro de control.
- **Panel.** Mismas cuatro secciones. Caelestia muestra el calendario del mes;
  Cortetsu, los eventos del día y el Pomodoro.
- **Ajustes.** Los dos abren una ventana con búsqueda y secciones.

El recorrido descubrió un fallo de Cortetsu: una tarjeta que se desplazaba
mientras entraba perdía su transición y se quedaba medio transparente hasta
caducar. Corregido en `modules/notifications/Wrapper.qml`, con regresión en
`scripts/features/test-cortetsu-notification-groups-runtime.py`.

## Qué trae Caelestia de nuevo

Desde agosto de 2026 (`git log` de sus repositorios):

- CLI reescrita en C++ sobre `caelestia-lib`, que comparte con el shell.
- Modelos de avisos y esquemas de color en C++; acciones de aviso por hints.
- Selector de región en varios monitores con anotaciones, y uso suelto por IPC.
- Fondos de vídeo con pausa automática, transiciones y vídeo como foto de perfil.
- Registro IPC interno, diálogo de archivos rehecho y página de OSD.
- Bloqueo que se restaura al iniciar, autenticación facial genérica y
  visibilidad de la contraseña.
- Esquinas de pantalla redondeadas y desenfoque desactivable.

Cortetsu ya tiene equivalente para fondos de vídeo (Orbital), selector de
archivos, desenfoque desactivable (`modules/settings/sections/WindowsSection.qml:56`),
grupos de avisos y anotación de capturas con swappy
(`modules/areapicker/AreaPicker.qml:86`).

## Qué se cambió en Cortetsu

1. **Caché de QML en disco.** `cortetsu-platform compose-loader` escribe un
   `shell.qml` mínimo, mueve el shell a `main.qml` y genera los `qmldir`. Qt
   guarda el resultado en `~/.cache/quickshell/qmlcache`, valida cada archivo por
   su fecha y solo recompila los que cambian. Se pagan unos 1,5 s una vez, en el
   primer arranque tras adoptarlo o tras actualizar Qt.
   - Si la copia local no carga, el shell vuelve solo a la vía `qs:`.
   - Si tampoco carga, `cortetsu shell reload` reinicia el servicio en lugar de
     dejar el escritorio vacío.
   - El build rechaza `import qs.…` y los imports de un archivo suelto: por
     `file:` duplicarían singletons o fallarían.
2. **Avisos medio transparentes.** El fallo descrito arriba.

No apareció QML sin referencias, así que no se eliminó código muerto.

## Qué se descartó

| Idea | Motivo |
| --- | --- |
| Pregenerar el bytecode con `qmlcachegen` | Medido: arranca en 1401 ms frente a 840 con la caché que escribe Qt y 1158 sin caché. Causa sin identificar |
| Reescribir la CLI en C++ | La de Cortetsu ya tarda menos en todas las órdenes medidas |
| Historial en SQLite o topes por app | Solo gana por encima de unos 300 avisos; el historial real tiene 64. Un tope borraría avisos que hoy se conservan |
| Reducir QML pasándolo a C++ | La caché ya quita el coste de compilar; un plugin C++ añade otra cadena de build |
| Supresión de emergentes por monitor | Mejora de función sin medición. Hoy una ventana a pantalla completa en cualquier monitor los oculta en todos (`services/Notifs.qml:55`) |
| Velocidad en el gesto de descartar, región en varios monitores, vídeo de perfil, vista previa de tres textos | Funciones nuevas sin relación con el rendimiento; quedan como ideas |

## Repetir la medición

```bash
base=$(cortetsu realm build 9275f094)
nuevo=$(cortetsu realm build .)
python3 scripts/verification/bench-realm-shells.py start --shell cortetsu=$base --shell cortetsu:after=$nuevo --shell caelestia=PREFIJO --wallpaper cortetsu/assets/wallpaper.webp
```

`start` acepta `--cold` (vacía la caché de páginas antes de cada arranque; usa
`sudo -n`) y `--first` (además, el `~/.cache` del realm). Los otros modos son
`idle`, `panels --shots DIR`, `notify` y
`cli --commands scripts/verification/bench-realm-cli.json`.

`PREFIJO` es un árbol con Caelestia instalado para `/workspace`, la ruta en que
el realm monta el workspace. En este orden: FTXUI, `lib` (`-DINSTALL_SUDOERS=OFF`),
`cli` y `shell`, cada uno con

```bash
cmake -S FUENTE -B BUILD -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/workspace -DCMAKE_PREFIX_PATH=PREFIJO -DCMAKE_INSTALL_RPATH=/workspace/lib -DCMAKE_INSTALL_LIBDIR=lib
```

y `DESTDIR=RAÍZ cmake --install BUILD`, donde `PREFIJO` es `RAÍZ/workspace`. El
shell necesita además `-DINSTALL_QSCONFDIR=/workspace/etc/quickshell/caelestia` y
libcava 1.0. El banco desactiva la inactividad de Caelestia: con sus valores por
defecto se bloquea a los 3 minutos y se mediría la pantalla de bloqueo.
