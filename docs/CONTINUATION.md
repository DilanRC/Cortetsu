# Continuación

Estado para retomar sin historial de conversación. Solo hechos vigentes; las
narrativas de sesión están en [history/](history/). Actualizado el 4 de
diciembre de 2026.

## Estado actual

| | |
| --- | --- |
| Rama y publicación | `main`, publicada: `origin/main` contiene `14222f06` y este registro. Todo push nuevo requiere autorización expresa de Dilan |
| Generación instalada | shell `20261204-223717-1654937`, revisión `ecfea287` (Orbital 2.1, primer fotograma del bloqueo, pulido de temas); `cortetsu test`, `install` y `verify` PASS el 2026-12-04, adoptada con reinicio de `cortetsu-shell` |
| Rollback | `cortetsu rollback` vuelve a `20261204-194641-1466879` (`09204b87`) |
| Código posterior a la generación | solo documentación y pruebas (`59a09b55`, `976466da`, `14222f06`): no cambia el comportamiento; no hace falta reinstalar |
| CI remoto | `14222f06`: los cinco workflows en verde (static validation, native owners, native end-to-end, coordinator and IPC, QML and native installation; comprobado con `gh run watch` el 2026-12-05). `59a09b55` y `976466da` fallaron en «QML and native installation» por dos pruebas nuevas que dependían del equipo local (reproductor, notificaciones, batería e ImageMagick); `14222f06` las corrige |

## Misiones recientes

| Misión | Estado | Fuente |
| --- | --- | --- |
| Orbital 2.0: biblioteca, historial, Workshop sin cuenta, reproducción | `DONE_WITH_CONCERNS`: QA física hecha el 4-12 en eDP-1; falta una suscripción completa en el cliente de Steam (acción de la cuenta de Dilan) y medir GPU/VRAM | [orbital-2.0/ESTADO.md](roadmap/orbital-2.0/ESTADO.md) |
| Settings 2.0: Ventanas, Overview, Iconos, ajustes por pantalla, volver al predeterminado | `DONE_WITH_CONCERNS`: QA física hecha el 4-12 (puntero, tres temas en las páginas nuevas); sin monitor externo real | [settings-2.0/MATRIZ_COMPARATIVA.md](roadmap/settings-2.0/MATRIZ_COMPARATIVA.md), [SETTINGS.md](SETTINGS.md) |
| ADR-010 ampliado: borde del OSD, avisos emergentes y transparencia por pantalla | `DONE`: instalado y QA física el 2026-12-04 con eDP-1 abajo/sin emergentes/opaca y HDMI-A-1 en los valores generales; OSD, avisos (van al historial y a la otra pantalla) y material respondieron en vivo | [ADR-010](architecture/adr-010-per-screen-preferences.md), [SETTINGS.md](SETTINGS.md) |
| Escala tipográfica por rol (Accesibilidad › Tamaño del texto) | `DONE`: instalado y QA física el 2026-12-04 al 125 % en Ajustes y el Hub; la QA encontró y corrigió la columna de Ajustes cortada y el salto de fila al aparecer «restablecer» | [SETTINGS.md](SETTINGS.md) |
| Notificaciones: cierre por la app y acciones no residentes | `DONE` (`d3c6c93f`, con prueba de regresión) | [NOTIFICATIONS.md](NOTIFICATIONS.md) |
| Pulido de temas Ink, Washi y Kurogane (4-12) | `DONE_WITH_CONCERNS`, sin instalar: el borde superior de los paneles en Washi era una línea negra; sus tonos de éxito y aviso estaban a 2,7:1 y 2,3:1; el bloqueo a 1280×720 tapaba el campo con las tarjetas de uso y la de música. El separador del menú del Launcher en Washi está verificado (1,36:1, Ink 1,28:1). Falta QA física del conjunto | [THEMING.md](THEMING.md#pulido-visual-2026-12-04) |
| Saneamiento de documentación, CI y registro de pruebas | ver el informe de la sesión; registro y gates en [TESTING.md](TESTING.md) | [TESTING.md](TESTING.md) |

La QA física de Orbital 2.0, Settings 2.0 y notificaciones ya está hecha; no
repetirla. Lo que no se pudo verificar está en la lista de pendientes.

## Pendientes reales

1. Monitor externo: hay uno en HDMI-A-1 (EDID genérico, sin serie). Falta
   reconectarlo en otro puerto y comprobar que conserva sus excepciones por
   pantalla y el anclaje del Hub; sin número de serie, dos monitores idénticos
   comparten clave (ADR-010).
2. Orbital: suscripción de punta a punta en el cliente de Steam. Orbital 2.1
   instalado y verificado el 2026-12-04: con la sesión bloqueada el estado pasa a
   `paused`/`locked` y los renderers bajan de 2 a 0 en ≤2 s, y vuelven al
   desbloquear. Medido con un vídeo 1080p a 30 fps por monitor: ~14 % CPU,
   ~400 MiB RSS, 6 MiB VRAM y 109 MiB GTT en la iGPU (evidencia en
   `~/.local/state/cortetsu/evidence/qa-vivo-20261204/`). Sin probar: un solo
   monitor con audio (ambos estaban silenciados). Siguiente optimización: un
   decodificador compartido cuando dos monitores reproducen el mismo vídeo
   (requiere cambiar el motor). La GPU NVIDIA no se puede medir hasta reiniciar
   (NVML: driver/library version mismatch el 2026-12-04).
3. Wi-Fi: cambio entre dos redes guardadas (solo hay un perfil).
4. Micrófono conectado en caliente (USB o Bluetooth): no hay equipo.
5. OSD y bloqueo: la latencia del primer fotograma está medida en el anidado
   (OSD ~18 ms = un vsync; bloqueo 295 → 83 ms, ver
   [PERFORMANCE.md](PERFORMANCE.md)). QA física 2026-12-04: entra sin parpadeo
   en eDP-1 y HDMI-A-1 a la vez. Falta: el bloqueo con el PNG
   real de fondo y la Radeon/NVIDIA a su frecuencia, que la escena diferida no
   parpadee al entrar en HDMI-A-1 y eDP-1 a la vez, el consumo del bloqueo y
   la privacidad (qué se ve antes de la primera pintura).
6. OAuth de Calendar: el token emitido el 2026-12-04 18:28 llega con
   `refreshTokenExpiresIn` nulo (la app ya no está en Testing). Confirmar
   después del 2026-12-12 que `cortetsu-calendar status` sigue en `ready` sin
   pedir login.
7. Escalado mixto y umbrales de energía: fuera por decisión de Dilan.

## Bloqueos

Ninguno para el desarrollo. Lo físico depende del hardware que falta (monitor
externo, micrófono externo, segunda red) o de la cuenta de Steam de Dilan.

## Decisiones vigentes

- Thermos en línea y en secuencia, sin subagentes.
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

`DONE_WITH_CONCERNS`; criterios y evidencia en
[hub-2.0/ESPECIFICACION.md](roadmap/hub-2.0/ESPECIFICACION.md). Instalado y
adoptado con reinicio de `cortetsu-shell` (`ec10720b`); QA física con puntero
real hecha (18/18); copia previa de preferencias en
`~/.config/cortetsu/preferences.json.pre-hub20`. Reserva: cambio de puerto de
un monitor físico. `ydotoold` no arranca (uinput «No such device»); para QA
física usar `scripts/integration/vinput.c` contra la sesión real.

