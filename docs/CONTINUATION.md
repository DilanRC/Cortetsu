# Continuación

Estado para retomar sin historial de conversación. Solo hechos vigentes; las
narrativas de sesión están en [history/](history/). Actualizado el 4 de
diciembre de 2026.

## Estado actual

| | |
| --- | --- |
| Rama y publicación | `main`; `origin/main` = `48e3eb21` (PR #52). Los commits locales posteriores no están publicados: `git push` requiere autorización expresa de Dilan |
| Generación instalada | sistema `20261204-071331-336563-251401774`, revisión `d3c6c93f`; `cortetsu test`, `install` y `verify` PASS |
| Rollback | `cortetsu rollback` vuelve a `20261204-064045-301798-561263654` |
| Código posterior a la generación | solo registro de procesos en el inventario de arranque, comentarios y formato (`64d2dbf8`): la lista de componentes de arranque instalada no muestra las dos entradas de Workshop hasta la próxima instalación. No cambia el comportamiento; no hace falta reinstalar |
| CI remoto | último resultado conocido: `48e3eb21` con «static validation» y «native owners» en rojo, corregidos localmente en `64d2dbf8`. Sin evidencia remota de los commits locales hasta que se publiquen |

## Misiones recientes

| Misión | Estado | Fuente |
| --- | --- | --- |
| Orbital 2.0: biblioteca, historial, Workshop sin cuenta, reproducción | `DONE_WITH_CONCERNS`: QA física hecha el 4-12 en eDP-1; falta una suscripción completa en el cliente de Steam (acción de la cuenta de Dilan) y medir GPU/VRAM | [orbital-2.0/ESTADO.md](roadmap/orbital-2.0/ESTADO.md) |
| Settings 2.0: Ventanas, Overview, Iconos, ajustes por pantalla, volver al predeterminado | `DONE_WITH_CONCERNS`: QA física hecha el 4-12 (puntero, tres temas en las páginas nuevas); sin monitor externo real | [settings-2.0/MATRIZ_COMPARATIVA.md](roadmap/settings-2.0/MATRIZ_COMPARATIVA.md), [SETTINGS.md](SETTINGS.md) |
| Notificaciones: cierre por la app y acciones no residentes | `DONE` (`d3c6c93f`, con prueba de regresión) | [NOTIFICATIONS.md](NOTIFICATIONS.md) |
| Saneamiento de documentación, CI y registro de pruebas | ver el informe de la sesión; registro y gates en [TESTING.md](TESTING.md) | [TESTING.md](TESTING.md) |

La QA física de Orbital 2.0, Settings 2.0 y notificaciones ya está hecha; no
repetirla. Lo que no se pudo verificar está en la lista de pendientes.

## Pendientes reales

1. Monitor externo: hay uno en HDMI-A-1 (EDID genérico, sin serie). Falta
   reconectarlo en otro puerto y comprobar que conserva sus excepciones por
   pantalla y el anclaje del Hub; sin número de serie, dos monitores idénticos
   comparten clave (ADR-010).
2. Orbital: suscripción de punta a punta en el cliente de Steam y medición de
   GPU/VRAM.
3. Wi-Fi: cambio entre dos redes guardadas (solo hay un perfil).
4. Micrófono conectado en caliente (USB o Bluetooth): no hay equipo.
5. OSD y bloqueo: latencia del primer fotograma, HDMI, privacidad y consumo.
6. Separador del menú del Launcher en Washi (verificado en Ink y Kurogane).
7. Comprobaciones archivadas como `pendiente` en
   [`archived-checks.txt`](../scripts/verification/archived-checks.txt):
   actualizarlas al contrato vigente o borrarlas.
8. Escalado mixto y umbrales de energía: fuera por decisión de Dilan.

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

## Misión en curso: Hub 2.0

Estado `PARTIAL`; especificación y criterios en
[hub-2.0/ESPECIFICACION.md](roadmap/hub-2.0/ESPECIFICACION.md).

- Hecho y verificado en Hyprland anidado: la posición del Hub (anclaje,
  distancia, punto libre) es una excepción por pantalla de ADR-010, con
  migración de los mapas por conector de 3.0. Sin commit ni instalación todavía.
- Siguiente: rediseño visual de islas en los tres temas con capturas por
  anclaje, auditoría de popouts (audio, red, Bluetooth) y bandeja en sesión
  real, línea base de rendimiento antes de tocar superficies.
- Antes de instalar: copiar `preferences.json` (la migración lo reescribe; ver
  el rollback de la especificación).

Al cerrar Hub 2.0, actualizar este documento y [ROADMAP.md](ROADMAP.md).
