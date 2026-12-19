# Continuación

Estado para retomar sin historial de conversación. Solo hechos vigentes; las
narrativas de sesión están en [history/](history/). Actualizado el 5 de
diciembre de 2026.

## Estado actual

| | |
| --- | --- |
| Rama y publicación | `main`, publicada: `origin/main` contiene `fa40bb40` (selector Alt+Tab) y este registro. Todo push nuevo requiere autorización expresa de Dilan |
| Generación instalada | shell `20261205-194021-101037`, revisión `fa40bb40` (selector Alt+Tab y selector de archivos activos); `cortetsu install` y `verify` PASS el 2026-12-05, adoptada con `hyprctl reload` y reinicio de `cortetsu-shell` |
| Rollback | `cortetsu rollback` vuelve a `20261205-135859-176905` (`8d822996`), y después `hyprctl reload`. Solo el selector: borrar `~/.config/xdg-desktop-portal/hyprland-portals.conf` y `systemctl --user restart xdg-desktop-portal` |
| Código posterior a la generación | ninguno |
| CI remoto | `fa40bb40` (selector Alt+Tab): los cinco workflows en verde, como antes `1e3d7f4a` (static validation, native owners, native end-to-end, coordinator and IPC, QML and native installation; comprobado con `gh run list` el 2026-12-05). `0d68e6bf`, `8d822996` y `9d2da657` fallaron en «QML and native installation»: la prueba del selector de archivos pulsaba Retroceso como root y salía de la carpeta de prueba; `1e3d7f4a` la corrige |

## Misiones recientes

Una misión es `DONE` cuando cumple sus criterios de aceptación. Lo que depende
de hardware que falta, de la cuenta de Dilan o del paso del tiempo es
seguimiento: no reabre la misión ni la deja en `BLOCKED`.

| Misión | Estado | Fuente |
| --- | --- | --- |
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
| Calendar: el token de Google se conserva salvo `invalid_grant` | `DONE`: `calendar-auth.json` registra la emisión; el token del 2026-12-04 no trae caducidad (`refreshTokenExpiresIn` nulo) | [CALENDAR.md](CALENDAR.md) |
| Saneamiento de documentación, CI y registro de pruebas | `DONE`: CI 5/5 en verde sobre `14222f06` (hoy, sobre `1e3d7f4a`) | [TESTING.md](TESTING.md) |

La QA física de estas misiones está hecha; no repetirla.

## Seguimiento

Comprobaciones complementarias. Ninguna bloquea el desarrollo ni reabre una
misión; se hacen cuando llegue la condición.

| Comprobación | Condición | Qué confirmar |
| --- | --- | --- |
| Persistencia del token de Calendar | después del 2026-12-12 | `cortetsu-calendar status` sigue en `ready` sin pedir login |
| GPU NVIDIA con Orbital | NVML responde desde el reinicio del 2026-12-05 | `bench-orbital-renderer.py` con la política `system` |
| Un solo monitor con audio en Orbital | un fondo con sonido en los dos monitores | solo un renderer lleva `--volume` (`/proc/<pid>/cmdline`); cubierto por prueba unitaria |
| Consumo con la sesión bloqueada | una medición con batería | descarga en reposo bloqueado frente a desbloqueado |
| Orbital 2.2 en la sesión real | dos fondos silenciados con las mismas opciones | un solo `linux-wallpaperengine`; cambiar uno no deja hueco en el otro |
| Selector Alt+Tab en la sesión real | uso diario | miniaturas reales y su fundido, insignias de audio y urgencia, la repetición al mantener Tab y SUPER+Tab enfocando ventanas del mismo workspace |
| Selector de archivos con apps reales | uso diario | Firefox (subir y guardar), una app Flatpak (portal de documentos), escala 1,5, recorrido con teclado y el respaldo GTK en vivo con el shell detenido |
| Cambio de puerto de un monitor | otro puerto de vídeo | el monitor conserva sus excepciones; sin número de serie, dos monitores idénticos comparten clave (ADR-010) |
| Wi-Fi entre dos redes guardadas | un segundo perfil de red | el cambio y el estado en el Hub |
| Micrófono en caliente | un micrófono USB o Bluetooth | aparece, se elige y el OSD lo refleja |
| Suscripción en Steam de punta a punta | que Dilan se suscriba en el cliente | Orbital detecta la descarga y reescanea (cubierto por `test-orbital-workshop-runtime.py`) |

Escalado mixto y energía: F4 reabierta por Dilan el 2026-12-18; triaje en [F4-triaje.md](roadmap/4.0-borrador/F4-triaje.md).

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
Seguimiento. `ydotoold` no arranca (uinput «No such device»); para QA
física usar `scripts/integration/vinput.c` contra la sesión real.

