# Continuación de Cortetsu 3.0

Documento para retomar sin historial de conversación. Actualizado el 3 de diciembre de 2026.

## Estado

| | |
| --- | --- |
| HEAD inicial de la sesión | `374e1502` (8 commits locales sobre `origin/main`, sin publicar) |
| HEAD final | ver `git log -1`; código en `e77bc94a`, más este documento |
| Generación instalada | dotfiles `20261203-190937-…-e77bc94a`; `cortetsu verify` PASS |
| Rollback | `cortetsu rollback` (generación anterior `20261201-001122-…-e5541bfc`) |
| Publicación | nada publicado; hace falta autorización expresa de Dilan para `git push` |

## Hecho en esta sesión

- Revisado el estado: entre `e5541bfc` (instalado) y `374e1502` solo había documentación, así que no hubo regresiones de código que corregir.
- Fase 1: el separador del menú del Launcher pasa a `CortetsuDivider` (`e77bc94a`). Se instaló. `test-qml-design-lint.py`, `test-cortetsu-launcher.py` y `test-cortetsu-launcher-host.py` pasan. La recarga suave no dejó avisos QML y sigue habiendo un solo `qs`.
- Orbital: la recarga suave terminó el supervisor, como está documentado. `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false` lo restauró.
- Registro: se corrigieron dos pendientes desfasados (galería y exploración del Launcher ya existían).

No verificado físicamente: el aspecto del separador nuevo en el menú contextual. Hacerlo exige abrir el menú con el puntero en la sesión real.

## Pendientes reales

1. Fase 2: repasar cada página de Ajustes contra ADR-008 (`docs/architecture/adr-008-premium-sobria.md`). Lista en `INVENTARIO_QML_3_0.md`.
2. Fase 6: cambio de red, Bluetooth, permisos y audio de entrada en vivo.
3. Fases 5 y 7 físicas: latencia del primer fotograma del OSD, HDMI, privacidad y consumo del bloqueo y segunda salida. Para HDMI y Bluetooth hace falta equipo.
4. El escalado mixto queda fuera por decisión de Dilan. No reincorporarlo sin que lo pida.

## Próxima tarea exacta

Pendiente 1. Abrir Ajustes en el arnés (`scripts/features/test-cortetsu-settings-runtime.py` renderiza 30 destinos en los tres temas). Comparar cada página con ADR-008 y corregir las que no lo cumplan, una por commit.

## Decisiones vigentes

- Thermos en línea y en secuencia, sin subagentes.
- Pruebas que matan procesos se hacen en un compositor anidado (`nested-regressions.py`, primer WS libre de eDP-1). No inyectar teclas en la sesión real.
- `cortetsu install` solo compila y verifica. Los atajos nuevos requieren `hyprctl reload`, y un componente QML nuevo, reiniciar `cortetsu-shell`.
