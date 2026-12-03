# Continuación de Cortetsu 3.0

Documento para retomar sin historial de conversación. Actualizado el 3 de diciembre de 2026.

## Estado

| | |
| --- | --- |
| HEAD inicial de la sesión | `374e1502` (8 commits locales sobre `origin/main`, sin publicar) |
| HEAD final | ver `git log -1`; último código en `25968c27` |
| Generación instalada | generación de `25968c27`; `cortetsu verify` PASS |
| Rollback | `cortetsu rollback` (generación anterior `20261201-001122-…-e5541bfc`) |
| Publicación | nada publicado; hace falta autorización expresa de Dilan para `git push` |

## Hecho en esta sesión

- Revisado el estado: entre `e5541bfc` (instalado) y `374e1502` solo había documentación, así que no hubo regresiones de código que corregir.
- Fase 1: el separador del menú del Launcher pasa a `CortetsuDivider` (`e77bc94a`). Se instaló. `test-qml-design-lint.py`, `test-cortetsu-launcher.py` y `test-cortetsu-launcher-host.py` pasan. La recarga suave no dejó avisos QML y sigue habiendo un solo `qs`.
- Orbital: la recarga suave terminó el supervisor, como está documentado. `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false` lo restauró.
- Registro: se corrigieron dos pendientes desfasados (galería y exploración del Launcher ya existían).

- Fase 2, repaso ADR-008 de Ajustes (`25968c27`). «Acerca de» pasa a `CortetsuHero` con texto `colorOnSurface`. El aviso de error de Wi-Fi ajusta su altura al contenido y muestra hasta 4 líneas. Gate de Ajustes PASS y captura de «Acerca de» revisada. Instalado.
- Sesión real: tras dos recargas suaves en el mismo proceso aparecieron 36 avisos `Regions.qml: Cannot find member data` (inline component `R`). Con `systemctl --user restart cortetsu-shell` desaparecen. Después del reinicio hay un `qs`, ningún zombi y Orbital restaurado con `replay`. Los dos avisos de hilo de QObject al arrancar ya salían desde el 27-11.

No verificado físicamente: el emblema de «Acerca de», que el arnés no pinta (ni antes ni después del cambio), y el aspecto del separador nuevo en el menú contextual. Hacerlo exige abrir el menú con el puntero en la sesión real.

## Pendientes reales

1. Fase 2: revisar a simple vista en la sesión real «Acerca de» (emblema sobre el hero) y el menú del Launcher. Con eso, la fase 2 puede pasar a DONE_WITH_CONCERNS.
2. Fase 6: cambio de red, Bluetooth, permisos y audio de entrada en vivo.
3. Fases 5 y 7 físicas: latencia del primer fotograma del OSD, HDMI, privacidad y consumo del bloqueo y segunda salida. Para HDMI y Bluetooth hace falta equipo.
4. El escalado mixto queda fuera por decisión de Dilan. No reincorporarlo sin que lo pida.

## Próxima tarea exacta

Fase 6, centros de servicio: probar en vivo el cambio de red Wi-Fi y el audio de entrada, que no necesitan equipo extra. Los avisos de hilo de QObject al arrancar se investigan aparte.

## Decisiones vigentes

- Thermos en línea y en secuencia, sin subagentes.
- Pruebas que matan procesos se hacen en un compositor anidado (`nested-regressions.py`, primer WS libre de eDP-1). No inyectar teclas en la sesión real.
- `cortetsu install` solo compila y verifica. Los atajos nuevos requieren `hyprctl reload`, y un componente QML nuevo, reiniciar `cortetsu-shell`.
- Tras más de una recarga suave, reiniciar `cortetsu-shell` antes de leer avisos del journal. Después, `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false`.
