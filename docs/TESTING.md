# Pruebas, CI y certificación

Qué se comprueba, dónde y cómo. El registro de cada comprobación (en qué
suite o workflow corre) es [`scripts/features/INDEX.md`](../scripts/features/INDEX.md),
generado; este documento explica las suites y los procedimientos.

## Suites

| Suite | Cómo se ejecuta | Qué cubre |
| --- | --- | --- |
| CI «Cortetsu static validation» | push y pull request (Ubuntu) | fuentes nativas y hashes congelados, sintaxis Bash, registro de pruebas, documentación, [`static-checks.txt`](../scripts/verification/static-checks.txt), Agent Realms, contrato Wall Utility |
| CI «Cortetsu QML and native installation» | push y pull request (contenedor Arch con snapshot fijo) | runtime nativo compilado, parseo de todo el QML, Qt Quick Test, instalación sin Python, [`qml-runtime-checks.txt`](../scripts/verification/qml-runtime-checks.txt), Ajustes reales |
| CI «Cortetsu native owners» | push y pull request | los nueve crates Rust (rustfmt, Clippy `-D warnings`, tests, build) y su paridad con las referencias Python congeladas |
| CI «Cortetsu coordinator and IPC» | push y pull request | coordinador Go (`gofmt`, `go test -race`, `go vet`), inventario nativo |
| CI «Cortetsu native end-to-end» | push y pull request | IPC entre lenguajes y política activa con el bundle nativo |
| CI «Arch Qt snapshot probe» | semanal y manual; nunca bloquea | si hay un snapshot de Arch más nuevo con Quickshell compilado para su Qt ([abajo](#snapshot-de-arch-linux)) |
| CI «Settings visual matrix» | manual | capturas de las páginas de Ajustes en los dieciséis temas |
| `cortetsu test` | local, desde el checkout | crates Rust, coordinador Go, pruebas Node, Qt Quick Test, fixtures de Quickshell y los envoltorios de `cortetsu/tests/*.sh` |
| `scripts/verification/build-regressions.sh STAGED` | local, sobre una generación de prueba: `STAGED=$(cortetsu/bin/build-runtime.sh --stage)` | runtime de superficies en Quickshell offscreen, lint de diseño estricto, registro de superficies |
| `scripts/verification/nested-regressions.py` | local, en el primer espacio libre de eDP-1 | lo que necesita un Hyprland anidado: bloqueo, inactividad, modo juego, atajos, Hub a pantalla completa, reproducción Orbital, escala mixta (`CORTETSU_TEST_SCALES=1,1.5`: Hub, OSD, launcher y Overview frente al tamaño lógico de cada salida) |
| `cortetsu test --developer` | local | oráculo histórico: ejecuta las copias de las pruebas del commit base, no las de HEAD |
| [QA física](PHYSICAL_QA.md) | a mano, en el portátil | hardware, PAM real, monitores, NVIDIA y energía |
| [Agent Realms](AGENT_REALMS.md) | `cortetsu realm qa .` | el checkout en un Hyprland headless privado, con capturas, auditoría de layout (`cortetsu-shell layoutAudit`: texto cortado o fuera de su caja, píldoras descentradas, celdas cortadas en una tira) e informe por superficie |
| [`bench-realm-shells.py`](../scripts/verification/bench-realm-shells.py) | local | banco, no gate: arranque, reposo, memoria por panel, primer uso de una vista (`open`), veinte recorridos por los fondos (`pictures`), coste por aviso y CLI de una o más generaciones, o de Caelestia, cada una en su realm ([comparación](roadmap/caelestia-comparativa.md)) |
| [`bench-compare.py`](../scripts/verification/bench-compare.py) | local | decide si dos bloques del banco se pueden comparar y qué dicen; rechaza los que cambian de perfil, de instrumento o salen de un árbol sin confirmar |
| [`qml-trace.py`](../scripts/verification/qml-trace.py) | local | resume una traza de `qmlprofiler`: tiempo propio de cada archivo QML en un arranque |

`cortetsu install` ya no ejecuta pruebas de funciones: compila y verifica.
Antes de instalar un cambio de shell, ejecutar `cortetsu test` y
`build-regressions.sh` sobre la generación de prueba.

Las pruebas que inician procesos o matan procesos se aíslan (namespaces de PID
y red, HOME temporal, sin sockets de la sesión). Nunca se inyectan teclas en la
sesión real ni se ejecuta `pkill` fuera de un namespace.

## Registro de comprobaciones

Una comprobación es un archivo `test-*` o `eval-*` en `scripts/features`,
`scripts/verification` o `cortetsu/tests`. Cada una está en una de estas
situaciones:

- **En CI**: la nombra un workflow, directamente o a través de un runner
  (`run-checks.sh` con una lista `*-checks.txt`, un `.sh` de `cortetsu/tests` o
  un driver de crate como `legacy_contracts.py`).
- **Local o manual**: solo la ejecutan `cortetsu test`, `build-regressions.sh`,
  `nested-regressions.py` o un workflow manual.
- **Archivada**: nada la ejecuta y figura en
  [`archived-checks.txt`](../scripts/verification/archived-checks.txt) con su estado:
  `manual` (necesita argumentos, hardware o la sesión real) o `pendiente`
  (falla con el código actual y hay que actualizarla o borrarla).

Las comprobaciones obsoletas (que prueban código retirado) se borran: el
oráculo histórico conserva su copia en el commit base y Git la historia.

Para añadir una comprobación:

1. Escribirla y verla fallar sin el arreglo que protege.
2. Añadir una línea a `static-checks.txt` (no necesita Quickshell ni binarios
   nativos) o a `qml-runtime-checks.txt` (sí los necesita). Si necesita un
   Hyprland anidado, añadirla a `nested-regressions.py`.
3. Regenerar el índice: `python3 scripts/verification/feature-contracts-index.py`.

`feature-contracts-index.py --check` corre en CI y falla si el índice está
desfasado, si un runner nombra una comprobación inexistente, si una
comprobación no tiene suite ni línea de archivo, si una archivada ya tiene
suite o si CI ejecuta la misma comprobación dos veces.

## Centro de Integraciones

| Comprobación | Qué prueba |
| --- | --- |
| `scripts/features/test-center-window.py [ESCENA…] [--themes] [--out DIR]` | La ventana, sección por sección, con teclas y clics; `--out` guarda las capturas |
| `scripts/features/test-center-routes.py` | Las diez tareas y cuántos pasos cuesta cada una |
| `scripts/features/test-center-{helper,google,system,ambient,home}.py DIR_NATIVO` | `cortetsu-center` contra servicios simulados: datos, fallos, plan y aplicar |
| `scripts/features/test-integrations-disabled.py` | Apagada, una integración no hace nada, tampoco en el Centro |

Ninguna usa una cuenta ni la red. `scripts/verification/capture-surfaces.sh DIR`
captura todas las superficies en los tres temas dentro de un realm, para comparar
antes y después de un cambio de diseño.

## Entrada simulada

Qué usar para mover el puntero o pulsar teclas en una prueba. Medido el 20 de
diciembre de 2026 con Hyprland 0.57.2.

| Vía | Resultado | Úsala para |
| --- | --- | --- |
| IPC del shell (`qs ipc --pid PID call …`) | funciona; no toca el foco ni el puntero | abrir, cerrar e inspeccionar en la sesión real |
| [`vinput.c`](../scripts/integration/vinput.c) en un Hyprland anidado (`launcher_harness.py`, `ws2_run.py`) | funciona: teclado, clic y rueda, con coordenadas exactas y sin salir del compositor de prueba | toda prueba con teclas |
| `vinput` con el `WAYLAND_DISPLAY` real | funciona: hover, clic y rueda reales, coordenadas exactas | puntero en la sesión real; nunca teclas |
| `ydotoold` (uinput) | Hyprland adopta el dispositivo, pero la aceleración de libinput cambia el recorrido (se pidieron 6 px y avanzó 2). `ydotool.service` arranca antes de que logind conceda la ACL de `/dev/uinput` y agota sus reintentos; lanzado después, funciona | comprobar la ruta evdev/libinput |
| uinput directo (`/dev/uinput`) | funciona: el dispositivo aparece en `hyprctl devices` | un dispositivo con capacidades concretas |
| `hl.dsp.cursor.move` por `hyprctl dispatch` | mueve el cursor sin generar hover ni clic | devolver el cursor a su sitio |
| `hyprctl dispatch 'hl.dsp.global("cortetsu:…")'` | lanza el atajo sin pasar por el teclado | la acción de un atajo |
| `wtype`, `ydotool key` | las teclas van a la ventana con foco, que puede ser una terminal | no en la sesión real |
| `wlrctl` | no está en los repositorios (solo AUR) y no aporta nada sobre `vinput` | — |
| `libinput debug-events`, `evtest` | solo leen, y piden root | ver qué llega de un teclado físico |
| Segundo asiento | Hyprland usa un único `seat0`: no aísla nada | — |

En la sesión real: comprobar antes de cada paso que el cursor sigue donde lo
dejó la prueba, abortar si se movió, capturar solo workspaces sin ventanas y
devolver workspaces y cursor al terminar.

El bloqueo se prueba en Hyprland anidado
(`test-cortetsu-lock-runtime.py`). En la sesión real solo lo abre la contraseña:
`loginctl unlock-session` no lo libera, así que un temporizador que lo llame no
sirve de rescate.

## Tras actualizar Qt o Quickshell

Repetir `cortetsu realm qa .` tres veces antes de instalar una generación. Los
fallos del recolector de Qt aparecen al azar, en una de cada dos o tres rondas,
y no los ven las pruebas cortas ni una sola QA. La señal en el registro del shell
es `RangeError: Maximum call stack size exceeded` o `Cannot find member data`.

`sudo python3 scripts/features/test-shell-live-env-runtime.py PID` comprueba en
un shell abierto que los ajustes de entorno de `shell.qml` han llegado a Qt.

## Documentación

`python3 scripts/verification/check-docs.py` corre en CI y falla con enlaces
internos rotos, anclas inexistentes, rutas de código citadas que no existen y
documentos generados desfasados (`scripts/features/INDEX.md`,
[`IPC.md`](IPC.md), [`qml-inventory.md`](architecture/qml-inventory.md)).
`--report` lista los hallazgos sin fallar. Los documentos de
[`docs/history/`](history/) solo se comprueban por enlaces hacia la
documentación vigente.

## Snapshot de Arch Linux

El job QML instala Quickshell y Qt de un día fijo del
[Arch Linux Archive](https://archive.archlinux.org/) (`ARCH_SNAPSHOT` en
[`calendar-pomodoro-ci.yml`](../.github/workflows/calendar-pomodoro-ci.yml)).
Motivo: Arch publica Qt antes de recompilar Quickshell. En ese intervalo
Quickshell avisa «Quickshell was built against Qt X but the system has updated
to Qt Y» y las pruebas que exigen un log limpio fallan. No se ocultan ese
aviso ni se simula la compatibilidad.

Estado al 4 de diciembre de 2026: Arch tiene `qt6-base 6.12.1-1` y
`quickshell 0.3.2-1`, compilado el 8 de octubre contra Qt 6.12.0. El anclaje
está en `2026/11/22`. El último día compatible es `2026/11/24`, con los mismos
`qt6-base 6.12.0-5` y `quickshell 0.3.2-1`; Qt 6.12.1 llegó el 25. Adelantar el
anclaje a ese día no cambia ninguna versión que importe, así que se mantiene.

Riesgo conocido: en un contenedor sin `xdg-desktop-portal`, Quickshell escribe
a veces `WARN: Call ... org.freedesktop.portal...` y las pruebas que exigen un
log sin `WARN` (por ejemplo `test-connectivity-credential-flow.py`) fallan de
forma intermitente. Pasó y falló con el mismo snapshot en dos ejecuciones
locales; no depende del día elegido.
`test-connectivity-password-copy.py` ignora ese aviso concreto (solo las
líneas `WARN` que nombran `FileChooser`); cualquier otro `WARN` sigue fallando.

Sonda manual del 4 de diciembre de 2026: el [archivo de paquetes de
Quickshell](https://archive.archlinux.org/packages/q/quickshell/) sigue en
`0.3.2-1`, sin recompilación para Qt 6.12.1. El anclaje sigue en `2026/11/22`.

**Detección.** El workflow «Arch Qt snapshot probe»
([`arch-qt-abi-probe.sh`](../scripts/verification/arch-qt-abi-probe.sh)) instala
cada lunes el snapshot del día anterior, arranca un shell vacío y busca el
aviso. Deja un `::notice::` cuando el día es compatible y más nuevo que el fijado,
y un `::warning::` mientras no lo sea. No bloquea nada. Se lanza a mano con
otro día desde *Actions → Arch Qt snapshot probe → Run workflow*.

**Adelantar el snapshot** cuando la sonda lo indique:

1. Cambiar `ARCH_SNAPSHOT` al día que dio la sonda.
2. Abrir un pull request: el job QML completo con ese día es la prueba de
   aceptación. Si falla por otra actualización del snapshot, corregir el
   código o quedarse en el día anterior; nunca forzar versiones mezcladas.

**Retirar el anclaje** cuando Arch recompile Quickshell tras cada Qt sin
intervalo durante al menos dos publicaciones de Qt seguidas: borrar la línea
`printf 'Server=...' > /etc/pacman.d/mirrorlist`, `ARCH_SNAPSHOT` y el comentario
del job, y cambiar `pacman -Syyuu` por `pacman -Syu`. La sonda se puede
conservar para detectar el siguiente desfase o borrarse junto con su script.

## Estados de certificación

Los informes y [CONTINUATION.md](CONTINUATION.md) usan estos estados:
`DONE` (completo y verificado), `DONE_WITH_CONCERNS` (requisitos cumplidos con
reservas), `IMPLEMENTED_UNVERIFIED`, `PARTIAL`, `BLOCKED`, `NEEDS_CONTEXT` y
`NOT_READY`. Un estado sube solo con la evidencia que se cita. `BLOCKED` se reserva para
un impedimento que imposibilita un requisito obligatorio; una comprobación
que espera hardware, una acción de la cuenta de Dilan o el paso del tiempo es
seguimiento ([CONTINUATION.md](CONTINUATION.md#seguimiento)) y no impide
cerrar la misión con `DONE`. CI remoto
cuenta como evidencia del HEAD en el que corrió, no de uno posterior.
