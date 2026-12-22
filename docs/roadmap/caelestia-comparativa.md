# Caelestia y Cortetsu: comparación medida

Medido el 2026-12-21 en Agent Realms, uno por shell, con el mismo compositor
(Hyprland headless, 1920×1080, escala 1), el mismo fondo y sin plugins.

| Proyecto | Revisión |
| --- | --- |
| Caelestia shell (`main`) | `392906cbcc7a6c8397f81af1140fb23020f964d7` |
| Caelestia cli (`main`) | `979a5e79299cbd4144f59435c1754093f85f9a8b` |
| Caelestia lib (`main`) | `4b30efa6a40e8e3268d3980a992ffa9aae1a880e` |
| Cortetsu antes | `9275f094a9cbb006a3ada15610bd57305e8fc419` |
| Cortetsu después | `aa088e914fd7c4929cde541acb2c71d6b70da81b` |
| Quickshell (ambos) | `quickshell-git 0.3.2.r11.g9b0f339` |

## Conclusión

Frente a `9275f094`, Cortetsu muestra la barra un 25 % antes en caliente (1036 ms
frente a 1378), despierta la CPU 2,8 veces por segundo en reposo en vez de 14,2 y un
aviso con 1000 guardados cuesta 57 ms en vez de 215.

- **Cortetsu hace mejor que Caelestia:** arranca un 18 % antes en caliente, despierta
  menos la CPU y gasta un 84 % menos en reposo, y cada aviso le cuesta entre un
  34 % y un 54 % menos. Su CLI responde entre 1,5 y 23 veces antes.
- **Caelestia ya no gana en ningún arranque medido.** Sin `~/.cache` tardaba menos;
  desde que el shell no escribe la caché de QML al arrancar, Cortetsu muestra la
  barra en 4121 ms frente a 4321. En frío empatan.

## Resultados

Cada celda es mediana / p95, n = 5 salvo la CLI (n = 30).

### Arranque

Milisegundos desde que se lanza `qs` hasta que el compositor muestra la barra.

| | Caliente | CPU de 5 s, caliente | Frío | Frío, sin `~/.cache` | Tras instalar |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cortetsu antes | 1378 / 1563 | 1965 / 2137 | 3752 / 3851 | 3804 / 3851 | – |
| Cortetsu después | 1036 / 1097 | 1504 / 1597 | 3613 / 4131 | 5448 / 5689 | 1322 / 1386 |
| Caelestia | 1267 / 1287 | 2120 / 2139 | 3630 / 3820 | 3892 / 3992 | – |

**Frío** vacía la caché de páginas antes de cada arranque. **Sin `~/.cache`** borra
además la caché de QML: Cortetsu la compila y la escribe. **Tras instalar** es el
primer arranque con la caché que deja `cortetsu install`; las páginas ya están en
memoria, como al reiniciar el shell después de instalar. Una caché dañada cuesta un
reinicio: 4713 / 13114 ms y 5 recuperaciones de 5.

**Segunda tanda: el shell deja de escribir la caché** (2026-12-21, un juego en
marcha, control repetido en la misma tanda):

| | Caché presente | Caché de QML vacía | Frío, sin `~/.cache` | Frío, caché recién calentada |
| --- | ---: | ---: | ---: | ---: |
| Cortetsu `af348f5c` | 1276 / 1298 | 3562 / 3705 | 5842 / 5946 | – |
| Cortetsu después | 1275 / 1352 | 1788 / 1835 | 4121 / 4178 | 1484 / 1497 |
| Caelestia | 1466 / 1586 | – | 4321 / 4406 | – |

Qt pide al disco que confirme cada archivo que escribe. Eso, y no compilar, era la
mayor parte del coste. La última columna es el primer arranque tras `cortetsu install`
o `cortetsu rollback`: los dos calientan la caché antes de terminar. Una
caché dañada cuesta un reinicio de `qs`: 3558 / 7886 ms, 5 recuperaciones de 5.

**La bimodalidad de Caelestia era del banco.** Cada ejecución del realm estrena
espacio de PID. El shell nuevo recibía el mismo PID que el que se mató, tomaba su
`shell.lock` por vivo y esperaba 5 s dormido (`QLockFile::tryLock`, sin CPU ni disco).
Al borrar el candado, 1,4 s en caliente frente a 6,4. En una sesión el PID cambia y
no ocurre. El banco ya lo borra.

### Reposo

Cinco muestras de 60 s tras 5 minutos de asentamiento, con los tres realms a la vez.

| | CPU, ms/min | Despertares/s | Procesos lanzados |
| --- | ---: | ---: | ---: |
| Cortetsu antes | 102 / 134 | 14,2 / 14,6 | 0 / 0 |
| Cortetsu después | 49 / 51 | 2,8 / 2,9 | 0 / 0 |
| Caelestia | 302 / 306 | 4,4 / 4,5 | 1 / 2 |

Los despertares venían de leer cada segundo los LED de Bloq Mayús y Bloq Num. Ahora la
tecla llega como evento. La memoria de esta tanda no se compara: tres shells a la vez
comparten bibliotecas y hubo intercambio. Medida al arrancar, en MiB de PSS: 424
antes, 410 después y 433 Caelestia. El banco sustituye `dbus-monitor`,
`systemd-inhibit` y `cortetsu-agents` por esperas: en la sesión siguen vivos, pero
sin bus de sistema salen al instante y el shell los relanzaba cada segundo.

### Memoria al abrir paneles

PSS en MiB tras abrir cada panel, y pico de RSS. Medido con `d06d0151`.

| | Reposo | Lanzador | Notificaciones | Panel | Ajustes | Pico de RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Cortetsu después | 411 / 416 | 445 / 457 | 462 / 471 | 475 / 487 | 473 / 479 | 606 / 610 |
| Caelestia | 435 / 436 | 460 / 461 | 465 / 468 | 480 / 483 | 494 / 500 | 682 / 727 |

### Coste por aviso

CPU en ms por aviso, según los avisos ya recibidos.

| | 64 | 300 | 1000 |
| --- | ---: | ---: | ---: |
| Cortetsu antes | 58 / 63 | 84 / 90 | 215 / 222 |
| Cortetsu después | 42 / 44 | 48 / 52 | 57 / 57 |
| Caelestia | 90 / 92 | 74 / 76 | 85 / 98 |

Queda un crecimiento de unos 0,016 ms por aviso guardado: releer, comprobar y
reescribir el archivo.

### CLI

Milisegundos por orden, y llamadas al sistema. Medido con `d06d0151`.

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

**Qué no dicen estas cifras.** En esta tanda la CLI de
Caelestia no estaba compilada: usó su fondo por defecto. El realm no tiene bus de sistema (UPower,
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
| Historial de avisos | `NotifStore` en C++ con SQLite; tope de 30 por app y 300 en total (`plugin/src/Caelestia/Models/notifstore.cpp:32-33`) | JSON con guardado incremental, hasta 2048 y tope opcional (`notification-helper/src/owner.rs`, `services/Notifs.qml`) | Ver «Coste por aviso» | **Implementado** |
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

Los dos proyectos son GPL-3.0; no se copió código de Caelestia.

Cortetsu ya tiene equivalente para fondos de vídeo (Orbital), selector de
archivos, desenfoque desactivable (`modules/settings/sections/WindowsSection.qml:56`),
grupos de avisos y anotación de capturas con swappy
(`modules/areapicker/AreaPicker.qml:86`).

## Qué se cambió en Cortetsu

1. **Caché de QML en disco.** `cortetsu-platform compose-loader` escribe un
   `shell.qml` mínimo, mueve el shell a `main.qml` y genera los `qmldir`. Qt
   guarda el resultado en `~/.cache/quickshell/qmlcache`, valida cada archivo por
   el contenido de su fuente y solo recompila los que cambian. El shell solo la
   lee. La escriben la instalación, el rollback y `cortetsu-qml-cache.service`
   tras actualizar Qt o borrarla ([RUNTIME.md](../RUNTIME.md)).
   - Si la copia local no carga, el shell vuelve solo a la vía `qs:`.
   - Si tampoco carga, `cortetsu shell reload` reinicia el servicio en lugar de
     dejar el escritorio vacío.
   - Qt no comprueba el cuerpo de un `.qmlc`: uno dañado tira `qs`. Tras una
     caída por señal, `cortetsu-shell.service` borra la caché y el siguiente
     arranque recompila.
   - El build rechaza `import qs.…` y los imports de un archivo suelto: por
     `file:` duplicarían singletons o fallarían.
2. **Avisos medio transparentes.** El fallo descrito arriba.

3. **Bloq Mayús y Bloq Num por evento.** `keybinds.lua` avisa al shell sin
   consumir la tecla; ya no se leen los LED cada segundo.
4. **Guardado incremental de avisos.** `cortetsu-notifications patch` recibe solo
   lo que cambia, y el shell ya no recorre ni interpreta el historial entero por
   aviso. Tope total y por aplicación en Ajustes › Avisos, sin límite de partida.
5. **Pantalla completa por pantalla.** Cada una acorta u oculta sus emergentes; las
   demás los conservan ([NOTIFICATIONS.md](../NOTIFICATIONS.md)).
6. **Recolector de Qt en una pasada** (`QV4_GC_TIMELIMIT=0` en `shell.qml`). Desde
   que el shell se carga por `file:`, el recolector incremental de Qt 6.12.1 soltaba a
   veces las propiedades de objetos vivos: los popouts del Hub dejaban de abrir y los
   clics atravesaban los paneles hasta reiniciar el shell. En la QA fallaban cerca de
   la mitad de las rondas; con el cambio, ninguna de 41. A cambio, cada recolección
   es una pausa de 20 a 48 ms, en vez de pasos de hasta 29.
7. **`--json` en la CLI** ([RUNTIME.md](../RUNTIME.md)).
8. **Código sin referencias.** Cuatro preferencias de avisos heredadas que nadie leía
   (`notificationFullscreenMode`, `notificationClearThreshold`,
   `notificationExpandThreshold`, `notificationGroupPreviewNum`), ocho carpetas y
   funciones de `Paths.qml` y cinco miembros sueltos. Quedan a propósito los que
   son contrato o tienen pruebas propias (`requestExplanation`, `connectHidden`,
   `setWakeAllowed`, `closeRetainedOverlaysExcept`).

## Qué se descartó

| Idea | Motivo |
| --- | --- |
| Pregenerar el bytecode con `qmlcachegen` | Medido: arranca en 1401 ms frente a 840 con la caché que escribe Qt y 1158 sin caché. Causa sin identificar |
| Reescribir la CLI en C++ | La de Cortetsu ya tarda menos en todas las órdenes medidas |
| Historial en SQLite | El guardado incremental quita el coste sin otro formato ni migración |
| Reducir QML pasándolo a C++ | La caché ya quita el coste de compilar; un plugin C++ añade otra cadena de build |
| Velocidad del gesto (`notifs.clearVelocity`) | Cortetsu no descarta arrastrando: usa botón, Escape o el teclado. Sin gesto no hay velocidad que ajustar |
| Región que cruce dos monitores | Cortetsu ya elige región por pantalla, con vista previa, copiar, guardar y editar en swappy. Cruzar monitores con escalas distintas obliga a remuestrear la captura, y no hay caso de uso |
| `screenshot --save/--edit/--clipboard/--quiet` | La vista previa ofrece las tres acciones y guarda si se cierra; para guiones, `grim` y `slurp` ya lo hacen |
| Diálogo de archivos | Ya existe ([FILE_CHOOSER.md](../FILE_CHOOSER.md)): teclado, búsqueda al escribir, ocultos con Ctrl+H y vista previa de imágenes. Reproducir vídeo dentro del diálogo mantendría un decodificador en el proceso del shell |
| Vídeo como foto de perfil | Un decodificador siempre activo para una imagen de pocos píxeles, contra el objetivo de reposo |
| Vista previa de tres textos por grupo | El grupo se abre con un clic y muestra cada aviso |
| `app` por categoría | El lanzador ya filtra por categoría y las aplicaciones por defecto son `xdg-open` y los atajos |
| TUI de instalación y orden para editar la configuración | `cortetsu install` no hace preguntas, así que no hay nada que presentar; la configuración se edita en Ajustes o se mueve con `cortetsu config export` e `import` |
| Un solo `config.json` y claves camelCase | Ya es así: `~/.config/cortetsu/preferences.json`. Atajos y energía van aparte porque ejecutan órdenes o los lee otro servicio |
| Esquema `dynamic-black` | Los temas de Cortetsu son identidades cerradas (Ink, Washi, Kurogane) con contraste comprobado; un negro puro dinámico no pasa por esa comprobación |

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
