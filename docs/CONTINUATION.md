# Continuación

Estado para retomar sin historial de conversación. Solo hechos vigentes; las
narrativas de sesión están en [history/](history/). Actualizado el 31 de
diciembre de 2026.

## Estado actual

| | |
| --- | --- |
| Rama y publicación | `main`, publicada el 2026-12-31. Publicar e instalar siguen el [permiso fijo](DEVELOPMENT.md#permiso-fijo-de-claude) |
| Generación instalada | shell `20261231-054915-1677750`, código de `13d75204`: [Cortetsu 7.0](roadmap/7.0/README.md). CI 5/5, `cortetsu verify` PASS, 835 comprobaciones de realm y las pruebas anidadas sin fallos, y sin errores de QML al arrancar. Adoptada con `hyprctl reload` y `cortetsu shell restart`. Resultados y lo que falta ver en el equipo: [ENTREGA.md](roadmap/7.0/ENTREGA.md) |
| Rollback | `cortetsu rollback` vuelve a `20261230-221312-307557` (`838fd682`); después, `hyprctl reload && cortetsu shell restart` y cerrar la sesión para que el portapapeles vuelva a guardarse. Ensayado con un HOME desechable, no en el portátil |
| Código posterior a la generación | Solo documentación |
| Candidata | [Cortetsu 7.1](roadmap/7.1/README.md) en la rama local `cortetsu-7.1`. **No está publicada ni instalada.** Todo lo demás de esta tabla es de 7.0 |
| CI remoto | `gh run list` para el último commit. Los fallos de `prompter` y `ports` solo ocurren en la sandbox local (sin keyring ni /proc legible) |

## Misiones recientes

Una misión es `DONE` cuando cumple sus criterios de aceptación. Lo que depende
de hardware que falta, de la cuenta de Dilan o del paso del tiempo es
seguimiento: no reabre la misión ni la deja en `BLOCKED`.

| Misión | Estado | Fuente |
| --- | --- | --- |
| Cortetsu 7.1: datos que no se pierden, teclado y arranque más rápido | `DONE_WITH_CONCERNS`: candidata local probada en aislado, sin CI remota ni instalación. Faltan las comprobaciones H1 a H10 | [7.1](roadmap/7.1/README.md), [INFORME.md](roadmap/7.1/INFORME.md) |
| Cortetsu 7.0: escenas, reglas, motivos, privacidad y estados reales | `DONE_WITH_CONCERNS`: las 14 fases instaladas el 2026-12-31. Reservas: siete comprobaciones con hardware real sin hacer y un arranque unos 50 ms más lento | [7.0](roadmap/7.0/README.md), [ENTREGA.md](roadmap/7.0/ENTREGA.md) |
| Uso diario: teclas, portapapeles y movimiento | `DONE`: instalado el 2026-12-26 y probado en Hyprland anidado; los atajos, con los programas instalados en un entorno sin red ni cuentas (`test-app-keys-nested.py`). Dilan confirmó el 2026-12-26, con su teclado y sus cuentas, WhatsApp, Steam y `Intro` para pegar. Un Steam abierto desde hacía horas no mostró su ventana con ninguna orden, ni con `steam` a secas; al arrancarlo de nuevo funcionó y la causa no se conoce. Desde la segunda entrega `Intro` pega, borrar una entrada borra su imagen y tres atajos sin programa abren Steam, WhatsApp y Obsidian | [PERFORMANCE.md](PERFORMANCE.md#teclas-y-movimiento-del-compositor-2026-12-26), [CLIPBOARD_QML.md](CLIPBOARD_QML.md) |
| Cortetsu 6.0: velocidad, sonido, gestos, capturas, iconos y Claude | `DONE_WITH_CONCERNS`: instalado. Falta el uso real de los gestos con los dedos, Gaming en un juego y los ventiladores tras suspender | [Cortetsu 6.0](roadmap/6.0-borrador/README.md) |
| Temas 2.0: doce temas, tres materiales e iconos | `DONE`: instalado y verificado el 2026-12-25 | [Temas 2.0](roadmap/temas-2.0/README.md) |
| Cortetsu 5.0: avisos, trabajo largo, pantalla, proyectos, juegos y automatización | `DONE_WITH_CONCERNS`: 14 piezas instaladas y el recorte vivo cancelado tras medirlo. Falta el uso real de lo que viene apagado y del portal cautivo en una red pública | [5.0](roadmap/5.0-borrador/README.md) |
| Centro 2.0: del listado a la decisión | `DONE`: las ocho olas instaladas el 2026-12-25 | [Centro 2.0](roadmap/centro-2.0/README.md) |
| Diseño y Centro de Integraciones (`SUPER + O`) | `DONE_WITH_CONCERNS`: instalado y con 15 integraciones activas en solo lectura. Las diez tareas frecuentes pasan de 118 a 43 pasos, medidos. QA de realm en Ink, Washi y Kurogane: 820 comprobaciones sin fallos en cada uno. Frente a `5709c9d0`, el arranque no cambia (barra en 750 ms) y en reposo la diferencia queda dentro del ruido (n=8: 42,3 y 44,4 ms de CPU por minuto, 2,6 y 2,8 despertares/s, 351 y 355 MiB de PSS). Reservas: ninguna escritura se ha probado contra una cuenta real, y lo que depende de Dilan está en el seguimiento | [INTEGRATIONS_CENTER.md](INTEGRATIONS_CENTER.md), [auditoría](design/AUDITORIA-2026-12-24.md), [integraciones.md](roadmap/4.0-borrador/integraciones.md#comprobado-con-las-cuentas-reales-2026-12-24) |
| Señales a cualquier proceso sin autorización, y `cortetsu kill` | `DONE`: servicio con el UID de Dilan y solo `CAP_KILL`, por socket de systemd. Hasta la entrega, n=20, mediana / p95: clic 9,3 / 10,1 ms y CLI 6,4 / 6,9 ms; con el servicio parado, 33,7 / 39,2 ms y 30,7 / 35,7 ms (objetivo: menos de 50). El clic se midió con la página real en un Hyprland anidado. `cortetsu realm qa`: 820 comprobaciones sin fallos | [HARDWARE_CENTER.md](HARDWARE_CENTER.md#señales-a-procesos-ajenos), [ADR-011](architecture/adr-011-signal-helper.md) |
| Recursión de los popouts, arranque sin caché y rollback | `DONE_WITH_CONCERNS`: causa en Qt demostrada (QTBUG-152364, [evidencia](evidence/qt-gc-incremental/README.md)) y ciclo de QML eliminado; 11 QA completas sin fallos, 6 con `QV4_GC_TIMELIMIT=0` y 5 sin él. Arranque sin `~/.cache`: 5842 a 4121 ms ([comparativa](roadmap/caelestia-comparativa.md)). Bloq Mayús y Bloq Num probados por Dilan con el teclado físico el 2026-12-23. Reserva: el ajuste del recolector se conserva | [ARCHITECTURE.md](ARCHITECTURE.md), [RUNTIME.md](RUNTIME.md) |
| Comparación con Caelestia (main) y cierre de sus reservas | `DONE`: medido en realm frente a `9275f094`: barra en caliente 1036 ms (antes 1378), 2,8 despertares/s en reposo (antes 14,2) y 57 ms por aviso con 1000 guardados (antes 215). `alarm_dbus` ya no es intermitente (0/150). Corregida una regresión de `d06d0151`: Qt soltaba propiedades de objetos vivos y los popouts dejaban de abrir ([ARCHITECTURE.md](ARCHITECTURE.md)). En la sesión real, el primer arranque tras instalar tarda lo mismo que los siguientes (1,32 y 1,31 s, con un juego en marcha) | [caelestia-comparativa.md](roadmap/caelestia-comparativa.md) |
| Orbital 2.0: biblioteca, historial, Workshop sin cuenta, reproducción | `DONE`: QA física el 2026-12-04 en eDP-1; GPU/VRAM medidas en la iGPU con Orbital 2.1 | [orbital-2.0/ESTADO.md](roadmap/orbital-2.0/ESTADO.md) |
| Orbital 2.1: pausa con la sesión bloqueada, un solo monitor con audio, medición del renderer | `DONE`: instalado (`ecfea287`); QA física el 2026-12-04: al bloquear, `paused`/`locked` y los renderers bajan de 2 a 0 en ≤2 s; vuelven al desbloquear. Por renderer de vídeo 1080p a 30 fps: ~14 % CPU, ~400 MiB RSS, 6 MiB VRAM, 109 MiB GTT (iGPU) | [RENDIMIENTO.md](roadmap/orbital-2.0/RENDIMIENTO.md#orbital-21-gpu-vram-y-energía) |
| Selector de archivos propio (portal FileChooser) | `DONE_WITH_CONCERNS`: instalado y activo (`8d822996`). QA física el 2026-12-05 con puntero virtual (vinput) por el portal real: OpenFile con filtro devuelve la URI (código 0), SaveFile sobre un archivo existente pide confirmación y «Reemplazar» devuelve código 0, Cancelar devuelve 1; el diálogo abre en el monitor enfocado (HDMI-A-1 y eDP-1); iconos nítidos en Ink. Respaldo a GTK si el shell no responde, cubierto por pruebas de contrato | [FILE_CHOOSER.md](FILE_CHOOSER.md) |
| Tejido: selector Alt+Tab | `DONE_WITH_CONCERNS`: instalado (`fa40bb40`). Prueba anidada de 61 comprobaciones (toque rápido, recencia entre workspaces y monitores, Shift+Tab, Esc, letra, Alt+\`, Alt+Q, Alt+número, puntero, suelta de Alt perdida, bloqueo); primer fotograma de la tira 15–22 ms, +11,5 MiB abierto y 0 en reposo. Miniaturas reales sin ver (negras en el anidado) | [SWITCHER.md](SWITCHER.md) |
| Orbital 2.2: un renderer para varias pantallas | `DONE_WITH_CONCERNS`: instalado (`5d18ccbd`). Monitores silenciados con las mismas opciones del motor comparten un proceso; con dos salidas anidadas el RSS baja de 645 a 459 MiB (vídeo) y de 571 a 292 MiB (escena), la CPU no cambia. Un fondo con sonido va solo. Reserva: cambiar o pausar un miembro pasa a los demás por la cubierta estática; sin QA física con dos fondos silenciados | [RENDIMIENTO.md](roadmap/orbital-2.0/RENDIMIENTO.md) |
| Latencia del OSD y del bloqueo | `DONE`: el bloqueo pasa de 295 a 83 ms hasta el primer fotograma (anidado, dos salidas, mediana de 10); el OSD ya mostraba en un vsync (~18 ms). QA física: entra sin parpadeo en eDP-1 y HDMI-A-1 a la vez | [PERFORMANCE.md](PERFORMANCE.md) |
| Settings 2.0: Ventanas, Overview, Iconos, ajustes por pantalla, volver al predeterminado | `DONE`: QA física el 2026-12-04 (puntero, tres temas); ajustes por pantalla comprobados con HDMI-A-1 real (ADR-010) | [settings-2.0/MATRIZ_COMPARATIVA.md](roadmap/settings-2.0/MATRIZ_COMPARATIVA.md), [SETTINGS.md](SETTINGS.md) |
| ADR-010 ampliado: borde del OSD, avisos emergentes y transparencia por pantalla | `DONE`: QA física el 2026-12-04 con eDP-1 y HDMI-A-1; tras desconectar y reconectar HDMI-A-1, eDP-1 conserva sus excepciones y el Hub su anclaje | [ADR-010](architecture/adr-010-per-screen-preferences.md), [SETTINGS.md](SETTINGS.md) |
| Escala tipográfica por rol (Accesibilidad › Tamaño del texto) | `DONE`: QA física el 2026-12-04 al 125 % en Ajustes y el Hub | [SETTINGS.md](SETTINGS.md) |
| Notificaciones: cierre por la app y acciones no residentes | `DONE` (`d3c6c93f`, con prueba de regresión) | [NOTIFICATIONS.md](NOTIFICATIONS.md) |
| Pulido de temas Ink, Washi y Kurogane; bloqueo en pantallas bajas | `DONE`: instalado (`ecfea287`); QA en la sesión real: el filo de Washi es claro (≈(240,234,224) sobre el papel) y el icono de éxito contrasta 4,81:1. El bloqueo a 1280×720 ya no tapa el campo | [THEMING.md](THEMING.md#pulido-visual-2026-12-04) |
| Calendar: el token de Google se conserva salvo `invalid_grant` | `DONE`: comprobado el 2026-12-24, con el token emitido el 2026-12-04: `cortetsu-calendar sync --force` leyó 59 eventos sin pedir sesión. `status` dice `ready` con solo tener el cliente configurado; la prueba del token es `sync` | [CALENDAR.md](CALENDAR.md) |
| Saneamiento de documentación, CI y registro de pruebas | `DONE`: CI 5/5 en verde sobre `14222f06` (hoy, sobre `1e3d7f4a`) | [TESTING.md](TESTING.md) |
| Cortetsu 4.0 F0 a F3: inventario, IPC v1 de solo lectura, motor de migración por formato y lote de integración P0/P1 | `DONE`: F0 y F1 con sus condiciones de salida probadas; F2 como motor y contrato con fixtures (ningún owner usa aún un formato schema 2); F3 con las 31 filas «Revisar» releídas y los 6 incrementos del lote 9 | [roadmap/4.0-borrador/README.md](roadmap/4.0-borrador/README.md), [F3-triaje](roadmap/4.0-borrador/F3-triaje.md) |
| Cortetsu 4.0 F4: escalado mixto, energía y experimentos | `DONE` por decisión de Dilan (2026-12-20). I-1 a I-4 y I-6 hechos; QA física el 2026-12-19 con HDMI-A-1 real (escalas 1,25 y 1,5, hotplug, tapa cerrada). I-5 (vatios de Orbital) dio «no concluyente» y no se repite | [F4-triaje](roadmap/4.0-borrador/F4-triaje.md) |
| Cortetsu 4.0 F5: launcher, tiempo, Hardware Center y fondo | `DONE` por decisión de Dilan (2026-12-20): L-1, L-2, T-1 a T-3, H-1 a H-3, W-1 y W-2 hechos. Las reservas de QA están en el seguimiento | [F5-triaje](roadmap/4.0-borrador/F5-triaje.md) |
| Cortetsu 4.0: integraciones autorizadas (30 de 75) | `DONE_WITH_CONCERNS`: 3 `VERIFIED`, 4 `SIMULATED`, 9 `ALREADY_COVERED` y 14 `AUTHORIZED_NOT_JUSTIFIED`. Las 16 con código tienen interruptor y apagadas no hacen nada; una prueba por integración lo exige | [integraciones.md](roadmap/4.0-borrador/integraciones.md) |
| Cierre de QML Next fase 4, telemetría de la fase 7 y limpieza | `DONE_WITH_CONCERNS`: `Storage` y `Cpu` usan un proceso por vista abierta en vez de uno por lectura; literales de geometría de 498 a 331; código muerto fuera; corregidos `SUPER+SHIFT+O`, la insignia del selector Alt+Tab y la auditoría de layout. La biblioteca de juegos se descarta: los siete títulos ya tienen lanzador. Reserva: bloqueo real con contraseña | [fase7-rendimiento.md](roadmap/4.0-borrador/fase7-rendimiento.md), [PHYSICAL_QA.md](PHYSICAL_QA.md) |

La QA física de estas misiones está hecha; no repetirla.

## Seguimiento

Comprobaciones complementarias. Ninguna bloquea el desarrollo ni reabre una
misión; se hacen cuando llegue la condición.

| Comprobación | Condición | Qué confirmar |
| --- | --- | --- |
| Cortetsu 7.0 en el equipo real | cada fila dice la suya | la tabla de [ENTREGA.md](roadmap/7.0/ENTREGA.md#sin-comprobar-en-el-equipo-real): batería crítica, escena con HDMI, audio por aplicación, compartir pantalla, pausa del portapapeles, juego a pantalla completa y expulsar un USB |
| Cortetsu 7.1 en el equipo real | después de instalarla | H1 a H10 de [INFORME.md](roadmap/7.1/INFORME.md#12-lo-que-solo-puede-comprobar-dilan); incluyen las siete de 7.0 |
| Portal cautivo | una red pública que pida iniciar sesión | sale un solo aviso y «Abrir la página» lleva a ella |
| Funciones de 5.0 apagadas de serie | uso diario; Dilan las encendió el 2026-12-25, salvo «Ventanas privadas» y los agentes de Codex | órdenes largas, Claude que te espera, espacio de proyecto, resumen de partida, últimos 30 segundos y scripts. Ajustes de antes: `~/.config/cortetsu/preferences.json.pre-5.0` y `~/.claude/settings.json.pre-cortetsu` |
| GPU NVIDIA con Orbital | NVML responde desde el reinicio del 2026-12-05 | `bench-orbital-renderer.py` con la política `system` |
| Un solo monitor con audio en Orbital | un fondo con sonido en los dos monitores | solo un renderer lleva `--volume` (`/proc/<pid>/cmdline`); cubierto por prueba unitaria |
| Consumo con la sesión bloqueada | una medición con batería | descarga en reposo bloqueado frente a desbloqueado |
| Orbital 2.2 en la sesión real | dos fondos silenciados con las mismas opciones | un solo `linux-wallpaperengine`; cambiar uno no deja hueco en el otro |
| Selector Alt+Tab en la sesión real | uso diario | miniaturas reales y su fundido (en el anidado salen negras) y las insignias de audio y urgencia. Lo demás pasa en la prueba anidada, repetida el 2026-12-24 |
| Selector de archivos con apps reales | uso diario | Firefox (subir y guardar) y una app Flatpak. El portal de extremo a extremo, el teclado, los tamaños de una escala 1,5 y la ventana real pasan en las pruebas del 2026-12-24 |
| Diálogo del llavero que no se cierra | visto 14 veces en 600 diálogos simultáneos y 3 en 520 con menos carga; nunca en la sesión real | gnome-keyring 51.1 desbloquea tras una contraseña errónea y no pide cerrar (`StopPrompting`); pasa igual en versiones anteriores de Cortetsu |
| Cambio de puerto de un monitor | otro puerto de vídeo | el monitor conserva sus excepciones; sin número de serie, dos monitores idénticos comparten clave (ADR-010) |
| Wi-Fi entre dos redes guardadas | un segundo perfil de red | el cambio y el estado en el Hub |
| Micrófono en caliente | un micrófono USB o Bluetooth | aparece, se elige y el OSD lo refleja |
| Suscripción en Steam de punta a punta | que Dilan se suscriba en el cliente | Orbital detecta la descarga y reescanea (cubierto por `test-orbital-workshop-runtime.py`) |
| Atenuar el fondo y rotación de fondos (4.0 F5 W-1, W-2) | uso diario | solo a la vista: que el atenuado cubra también un fondo de Orbital en marcha. Las pausas por bloqueo, modo juego, pantalla completa, Orbital o clima pasan en las pruebas del 2026-12-24 |
| Launcher, Tiempo y Hardware Center (4.0 F5) | un USB a mano | el USB en «Unidades extraíbles» y el sonido de una alarma con el equipo suspendido. `>proy`, alarmas, cambio de hora, volúmenes y puertos pasan en las pruebas del 2026-12-24 |
| Google Tasks | que haya alguna tarea en la cuenta conectada | API activa y lectura correcta el 2026-12-24, con la lista vacía aquí y en la web; falta ver una tarea real en Centro › Tareas |
| WARP | cuando Dilan quiera usarlo | conectar y desconectar desde el Centro; hasta ahora solo se ha leído su estado |
| Escrituras del Centro | la primera vez que Dilan use cada una | el plan dice lo que va a pasar y pasa eso: crear un evento (pide permiso de escritura), reintentar una ejecución, volver a desplegar, conectar Tailscale, exportar e importar |
| Suscribirse desde el Centro y fondos según clima | la sesión de Steam de Dilan; un fondo asignado a un cielo | el fondo aparece en la biblioteca; el fondo cambia con el cielo |
| Quitar `QV4_GC_TIMELIMIT=0` | el Qt mínimo admitido incluye `05e8f27e726c` | [main.cpp](evidence/qt-gc-incremental/main.cpp) da 42 y pasan tres `cortetsu realm qa` sin el ajuste |
| Caché de QML tras actualizar Qt | la próxima actualización de Qt o Quickshell | `journalctl --user -u cortetsu-qml-cache` muestra la recompilación; repetir tres `cortetsu realm qa` ([TESTING.md](TESTING.md#tras-actualizar-qt-o-quickshell)) |
| Reporte para Quickshell | que Dilan decida enviarlo | borrador en [qt-gc-incremental](evidence/qt-gc-incremental/README.md) |
| Bloqueo real tras el 2026-12-20 | Dilan, con su contraseña | contraseña errónea y correcta; procedimiento en [PHYSICAL_QA.md](PHYSICAL_QA.md) |

## Bloqueos

Ninguno.

## Decisiones vigentes

- Thermos en línea y en secuencia. Delegación solo en serie: Opus coordina y
  revisa, un único hilo de Sonnet (implementa) o Haiku (explora) a la vez.
- Las pruebas que matan procesos van en un compositor anidado
  (`nested-regressions.py`, primer espacio libre de eDP-1) o en namespaces. No
  se inyectan teclas en la sesión real; las superficies se cierran por IPC.
- `cortetsu install` solo compila y verifica. Un atajo nuevo requiere
  `hyprctl reload`; un componente QML nuevo, reiniciar `cortetsu-shell`. Tras
  más de una recarga suave, reiniciar `cortetsu-shell` antes de leer el journal
  y restaurar Orbital con `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false`.
- El aspecto de las ventanas vive en `preferences.json` y lo lee `hyprland.lua`
  ([ADR-009](architecture/adr-009-hyprland-reads-shell-preferences.md)).
- Un ajuste por pantalla se lee con `CortetsuConfig.forScreen`; la ruta debe
  estar en `ScreenPrefs.SCOPED` y en `SCREEN_PATHS` (Rust) a la vez
  ([ADR-010](architecture/adr-010-per-screen-preferences.md)).
- El predeterminado de cada ajuste es `CortetsuConfig.defaultOf(ruta)`; no crear
  tablas paralelas.
- Toda comprobación nueva se registra en una lista de CI o en
  `archived-checks.txt`; el snapshot de Arch se mueve solo a un día que la sonda da por compatible y que pasa el job QML completo
  ([TESTING.md](TESTING.md#snapshot-de-arch-linux)).

## Hub 2.0

`DONE`; criterios y evidencia en
[hub-2.0/ESPECIFICACION.md](roadmap/hub-2.0/ESPECIFICACION.md). Instalado y
adoptado con reinicio de `cortetsu-shell` (`ec10720b`); QA física con puntero
real hecha (18/18); copia previa de preferencias en
`~/.config/cortetsu/preferences.json.pre-hub20`. El cambio de puerto de un monitor físico está en
Seguimiento. Para el puntero de la QA física,
`scripts/integration/vinput.c`; las demás vías, en
[TESTING.md](TESTING.md#entrada-simulada).

