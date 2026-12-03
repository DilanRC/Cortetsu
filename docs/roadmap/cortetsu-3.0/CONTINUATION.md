# Continuación de Cortetsu 3.0

Documento para retomar sin historial de conversación. Actualizado el 3 de diciembre de 2026 (segunda sesión del día).

## Estado

| | |
| --- | --- |
| HEAD inicial de la sesión | `01c25748` (12 commits locales sobre `origin/main`, sin publicar) |
| HEAD final | ver `git log -1`; último código en `a2db3b27` |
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

## Hecho en la segunda sesión del 3-12

Estados: I = implementado, P = probado, In = instalado, F = verificado físicamente en eDP-1.

| Cambio | Commit | Estado |
| --- | --- | --- |
| Inline component `R` de `drawers/Regions.qml` pasa a `RegionCutout.qml` | `1adbf517` | I P In F |
| Tema de iconos inicializado en el hilo principal (`shell.qml`) | `702d1119` | I P In F |
| Indicador MIC en la `StatusPill`, mezclador sin streams de captura | `a2db3b27` | I P In F |
| Fase 2: emblema de «Acerca de» en Ink, Washi y Kurogane | — | F |
| Fase 2: separador del menú del Launcher en Ink y Kurogane | — | F; Washi sin verificar |

**Avisos de `Regions.qml`.** Reproducido en el `qs` real, sin instalar nada: aparecen desde la 3.ª `Quickshell.reload(false)` seguida. Una instancia aislada mínima, con el mismo patrón y cambiando el symlink de generación, no lo reprodujo en 5 recargas. Los avisos salen después de `Configuration Loaded`: es el motor nuevo el que evalúa los objetos del inline component, y su caché de propiedades queda obsoleta entre motores. Es el mismo fallo de Qt que `Lean`/`Glide` (ver `docs/` de la fase 4). Corrección: el componente pasa a un archivo propio. Tras el arreglo: 6 recargas seguidas, 0 avisos, un `qs`, RSS estable (576–591 MB).

**Avisos de hilo de `QObject` (desde el 27-11).** El plugin de tema de plataforma `qtengine` (`libqt6engine-plugin.so`, `QT_QPA_PLATFORMTHEME=qtengine`) se inicializa la primera vez que se busca un icono. La primera búsqueda era un `image://icon` asíncrono, así que ocurría en el hilo `QQuickPixmapReader`. En una instancia aislada salen 2 avisos y ninguno sin `qtengine` o sin iconos. Una llamada a `Quickshell.iconPath()` en la raíz los elimina. Tras instalar: arranque y 5 recargas sin avisos.

**Avisos de `Time.qml` y `CortetsuHypr.qml` («Unable to assign [undefined]»).** Salen unos 300 ms después de cargar, al destruirse el motor saliente, y no en todas las recargas. Son bindings del motor viejo, no afectan al nuevo y no se cambiaron.

**Micrófono.** Comprobado en Quickshell 0.3.2 con `pw-record` contra nodos reales: un stream de captura informa `isSink=false`, igual que uno de reproducción. Por eso se separan por `media.class` (`Stream/Input/Audio`). Una captura del monitor de un sink lleva `stream.capture.sink=true` y no cuenta como uso del micrófono. Evidencia física: `~/.local/state/cortetsu/qa-fisica-20261203/mic-secuencia.png`, con micrófono Ryzen HD Audio y volumen restaurado a 1.00.

**QA física.** Se hizo en el WS 4 vacío, con `scheme.json` y `preferences.json` restaurados byte a byte (hashes `9cb28ff9…` y `87294061…`). La prueba de Washi del menú se interrumpió porque Dilan volvió a su WS: la captura con ventanas personales se borró y se detuvo `ydotoold`. Al cambiar de tema, `themeProfiles` se reescribe y hay que restaurarlo.

Tests de texto desfasados antes de esta sesión, fuera de los gates: `test-contentwindow-focusgrab-parity.py`, `test-osd-host.py` y `cortetsu/tests/test-status-pill.sh`.

## Pendientes reales

1. Separador del menú del Launcher en Washi, con Dilan ausente o en el arnés. Clic derecho real con `ydotool`, socket `/run/user/1000/.ydotool_socket`.
2. Wi-Fi: el cambio entre dos redes guardadas sigue sin probarse en vivo, porque solo hay un perfil y la otra red pide contraseña. Desconexión y reconexión **verificadas físicamente el 3-12** con autorización de Dilan, con un rescate programado `systemd-run --on-active=30` que se canceló después. NetworkManager pasó a `connected (local only)` y el icono del Hub a Wi-Fi tachado. Tras `nmcli con up` volvió a `connected` y al icono activo; ping correcto. Evidencia: `qa-fisica-20261203/wifi-secuencia.png`.
3. Micrófono conectado en caliente (USB o Bluetooth): no hay equipo.
4. Fases 5 y 7 físicas: latencia del primer fotograma del OSD, HDMI, privacidad y consumo del bloqueo.
5. Escalado mixto: fuera por decisión de Dilan.

## Próxima tarea exacta

Todas las fases del plan maestro están en DONE_WITH_CONCERNS o VERIFIED. Lo pendiente necesita a Dilan o equipo. Si autoriza el corte de red, hacer el pendiente 2. Si no, preparar una misión de producto nueva (Settings comparable a end-4 en profundidad de personalización), que requiere su visto bueno de alcance.

## Decisiones vigentes

- Thermos en línea y en secuencia, sin subagentes.
- Pruebas que matan procesos se hacen en un compositor anidado (`nested-regressions.py`, primer WS libre de eDP-1). No inyectar teclas en la sesión real.
- `cortetsu install` solo compila y verifica. Los atajos nuevos requieren `hyprctl reload`, y un componente QML nuevo, reiniciar `cortetsu-shell`.
- Tras más de una recarga suave, reiniciar `cortetsu-shell` antes de leer avisos del journal. Después, `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false`.
