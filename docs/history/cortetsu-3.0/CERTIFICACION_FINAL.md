# Certificación final de estabilización (30 de noviembre de 2026)

Misión «CORTETSU 3.0 — MISIÓN FINAL DE ESTABILIZACIÓN Y CERTIFICACIÓN».
Dilan pidió omitir la fase 5 (escalado físico mixto). Evidencia completa en
`~/.local/state/cortetsu/certificacion-20261130/`.

## Estado

| | |
| --- | --- |
| HEAD al empezar esta misión | `09628de5` (= `origin/main`) |
| HEAD final | `35ca27c1` + este documento, local, sin publicar |
| `507d5d31` y `df0bfd09` (estado del 24-11) | ancestros de HEAD: integrados |
| Generación activa | `20261130-170008-586248`, `repositoryRevision` = `35ca27c1` |
| Rollback | `previous` → `20261130-162745-327790`; `cortetsu rollback` |
| Publicación | sin push en esta misión. Los commits anteriores de la sesión (hasta `09628de5`) se publicaron antes de recibir esta misión, siguiendo AGENTS.md |

## Fase 1 — Código, instalación y estado real

Sesión real de Hyprland (eDP-1). Un `qs`, un supervisor Orbital, un
renderer; sin zombis ni huérfanos. La generación activa corresponde al HEAD
probado (`BUILD.json`).

Incidencia del entorno: Qt subió a 6.12.1 y Quickshell 0.3.2 estaba
compilado contra 6.12.0 (aviso de posible cierre; `cortetsu test` lo cuenta
como fallo). `yay -S --rebuild quickshell-git` instaló `cachyos/noctalia-qs`
y el shell dejó de arrancar. Se recompiló `quickshell-git 0.3.2.r11` desde
AUR con makepkg contra Qt 6.12.1 y se retiró noctalia-qs; shell activo sin
aviso.

## Fase 2 — Orbital con contextos

Defecto reproducido: con un contexto activo, un cambio manual que fallaba
dejaba el monitor en `error` con la cubierta estática hasta salir del
contexto (`reconcile_context` ya daba por intentado el objetivo).

Corrección (`2db1d532`): cada transición guarda la selección que sonaba
(`fallback`); si falla (renderer que sale, superficie perdida, timeout), el
supervisor emite `apply-reverted` y vuelve a ella sin salir del contexto. Un
fallback no registra otro (sin bucles); se borra al confirmarse la
transición y al detener. Las confirmaciones viejas siguen filtradas por
generación. Además `orbital replay` ya no devuelve `false` antes de que el
supervisor responda.

| Escenario | Resultado |
| --- | --- |
| Contexto activo + cambio manual cuyo renderer cae a mitad de aplicar | vuelve el fondo del contexto, `active` (prueba anidada; roja sin el arreglo) |
| Restauración fallida al salir del contexto | el baseline se conserva y se reintenta (unitaria, roja sin el arreglo) |
| Contexto con perfil, mismo contexto efectivo, override manual, salida | conserva o restaura según la política (prueba anidada) |
| Dos solicitudes consecutivas | la segunda se rechaza como `busy` |
| Caída del renderer activo | dos reinicios y luego error con fondo estático |
| Monitor desconectado y reconectado | vuelve a reproducir; el otro monitor intacto |
| Otro propietario del fondo | rechazado, su proceso intacto |
| Sesión real | `replay` aplica a la primera; renderer solo en la Radeon (`renderD129`), NVIDIA `suspended` |

No probado en la sesión real: provocar el fallo (exige matar procesos; la
misión pide hacerlo en un compositor aislado).

## Fase 3 — Pin histórico

`pins/{system,shell,dotfiles}.txt` fijaban el checkpoint b586c90, cuyas
generaciones se borraron el 23-10 (metadatos en `gc-backups/20261023-…`).
Con permiso de Dilan se quitaron las tres líneas (copias `*.bak-20261130`).
`cortetsu install` termina sin errores; `previous` disponible.

## Fase 4 — Certificación visual

`cortetsu realm qa` (oscuro/claro × transparencia, movimiento reducido):
155 comprobaciones, 0 fallos, 80 capturas, 0 avisos sin clasificar. Revisadas
las hojas de contacto de las rondas oscura y clara. Defecto encontrado y
corregido (`35ca27c1`): el estado vacío de Overview desaparecía sobre un
fondo claro; ahora va sobre su propia tarjeta. La QA se repitió sobre el HEAD
final (`realm-qa-final/`): 155 comprobaciones, 0 fallos; captura `overview-empty-light-fixed.png`.

Menú contextual del launcher: hover y desinstalar por tipo de acceso
(pacman, Steam, acceso propio), reproducido con puntero real en Hyprland
anidado y confirmado por Dilan en vivo.

## Fase 6 — Rendimiento y estabilidad

| Medida | Valor |
| --- | --- |
| PSS del shell tras reinicio (reposo) | 421,86 MiB; 470,74 MiB tras instalar y reproducir |
| 40 popouts + 10 menús de bandeja (anidado) | RSS −9 MiB al final, sin superficies colgadas |
| CPU en reposo, 10 s | qs 0,2 %; renderer 5,3 % (con la batería de pruebas corriendo) |
| GPU del renderer | solo Radeon integrada; NVIDIA `suspended` |

Las cifras de PSS no son comparables con 665,88/671,35 MiB del 24-11: aquellas
eran tras recargas suaves que retienen el motor anterior; estas, tras
reinicio limpio del servicio.

## Fase 7 — Funcional

- `cortetsu test --developer`: aprobado (189 bloques), tras recompilar Quickshell.
- `nested-regressions.py`: bloqueo PAM, inactividad, modo juego, editor de
  atajos, reproducción Orbital y Hub bajo pantalla completa: todo PASS.
- Clippy `-D warnings` limpio en desktop, hardware y platform; rustfmt limpio.
- Lint de diseño QML estricto: 0 hallazgos.

Simulado, no en hardware: Warframe (no instalado), CAVA/EQ (inactivos), el
fallo de Orbital en la sesión real.

## Fase 5 — Omitida

Por decisión de Dilan. Sigue verificado solo en anidado (100 % y 125 %).

## Cierre definitivo (misión del 30-11, segunda parte)

Evidencia: `~/.local/state/cortetsu/certificacion-final-20261130/` (índice en `INDICE.md`).

| | |
| --- | --- |
| Revisión del código certificado | `e5541bfc` (local, sin push) |
| Generación activa al certificar | `20261130-181115-946824` = `e5541bfc`; `cortetsu verify` PASS |
| Rollback al certificar | `previous` = `20261130-170008-586248` (`35ca27c1`) |

**Tres temas, uno por uno.** `cortetsu realm qa --theme` (nuevo): Ink, Washi y
Kurogane, 160 comprobaciones cada uno, 0 fallos, 0 avisos sin clasificar, 80
capturas por tema revisadas lado a lado contra los ocho conceptos.
Defectos encontrados:

- Bloqueo en Washi (real, corregido en `fc0524a9`): reloj, fecha, marca,
  emblema y pista se pintaban con la tinta oscura de Washi sobre el cielo
  nocturno y casi no se leían. Ahora usan la tinta del cielo (como las
  estrellas). Contraste medido en píxeles: Ink 11,9; Washi 10,4; Kurogane 5,6.
  `test-cortetsu-lock-card-runtime.py` falla sin el arreglo.
- Herramienta (`e5541bfc`): el tema se perdía tras la 1.ª ronda porque
  `scheme.json` manda sobre `preferences.json`; y el visor polkit pintaba
  siempre Ink. Ambas corregidas; corridas inválidas apartadas en `descartado-*`.

Sin otros defectos importantes: Washi conserva papel claro con sombra y
borde; Kurogane, esquinas metálicas, mayúsculas y botones rectos.

Matriz (R = realm con compositor real; S = arnés sintético):

| Familia | Ink | Washi | Kurogane |
| --- | --- | --- | --- |
| 01 Ajustes | R | R | R |
| 02 Ajustes rápidos | R | R | R |
| 03 Launcher | R | R | R |
| 04 Hub y popouts | R | R | R |
| 05 Notificaciones y centro | R | R | R |
| 06 Audio / mini OSD | R (popout) · S (OSD) | R · S | R · S |
| 07 Bloqueo | R | R (tras arreglo) | R |
| 08 Widgets / Dashboard | R | R | R |

**Sesión real.** Cambio de tema en vivo Washi → Kurogane → Ink por
`cortetsu-scheme theme`: el shell siguió cada cambio sin avisos. No hay
capturas en vivo: el WS activo tenía una ventana personal. Preferencias y
`scheme.json` restaurados byte a byte (hashes iguales); Hub intacto.

**Orbital.** La recarga suave terminó el supervisor (está documentado: es hijo
de `qs`; «restaurar al iniciar» está desactivado en tu selección).
`orbital replay` lo restauró: `active`, mismo proyecto, 24 FPS, `renderD129`
(Radeon). La NVIDIA queda `active` porque Hyprland la mantiene para
`HDMI-A-1` encendido, no por Orbital. Prueba anidada de Contextos:
`test-orbital-nested-playback.py` pasó de nuevo desde `1c54762f` con el helper
instalado de `e5541bfc`. Verificó la restauración de la selección base, la
conservación del renderer para el mismo perfil efectivo y el cambio manual.
Al provocar la caída del renderer durante un cambio manual, volvió el fondo
anterior sin salir del contexto. Evidencia: `orbital-contextos-1c54762f.log`.

**Gates.** `cortetsu test` aprobado; `test-cortetsu-realm.sh` y
`test-cortetsu-lock-runtime.py` PASS. Un `qs`, un supervisor, un renderer, sin
zombis ni timers de prueba. Thermos en línea y en secuencia (no independiente).

**Limitaciones opcionales (sin cambios):** Warframe no instalado; CAVA y EQ
inactivos; el motor no expone FPS presentados (se reportan commits EGL/s, no FPS).

Veredicto de la misión **DONE_WITH_CONCERNS** por las limitaciones indicadas y
la evidencia sintética del mini OSD. Las comprobaciones físicas pendientes
del plan maestro están en el [registro por fase](REGISTRO.md).

## Seguimiento físico del 1 de diciembre de 2026

Sesión instalada de Cortetsu, eDP-1 a 1920×1080 y escala 1.
`cortetsu verify` pasó. Evidencia local en
`~/.local/state/cortetsu/qa-fisica-20261201/`.

| Prueba | Resultado |
| --- | --- |
| Mini OSD de volumen | El aviso mostró 90 % en Ink y 92 % en Washi y Kurogane. El foco de la ventana se conservó en una corrida separada en Ink. Se restauraron el volumen de 100 %, las preferencias y el esquema inicial byte a byte. |
| Mini OSD de brillo | En Ink, IPC de Cortetsu puso eDP-1 al 95 %. El panel y el aviso reflejaron el cambio. Se restauró el valor inicial (65535). |
| Tiempo de aparición del OSD | Muestreo por capturas, sin medir el primer fotograma. El aviso de volumen no estaba en la primera captura y apareció en la siguiente. El de brillo ya estaba visible en la captura adquirida a 399 ms de la llamada IPC. |
| Ajustes rápidos | Abrió en el shell instalado. `drawers toggle osd` lo devolvió a cerrado. |
| Wi-Fi y avisos | NetworkManager escaneó puntos de acceso mientras conservaba la conexión. Después de reanudar reportó Wi-Fi conectado. El aviso de prueba enviado por D-Bus fue visible. |
| Audio y MPRIS | VLC pasó de pausa a reproducción en PipeWire y volvió a pausa. El mini OSD multimedia apareció al iniciar Spotify desde Cortetsu, con Spotify seleccionado como reproductor activo. Spotify volvió a pausa y a la posición inicial. |
| Suspensión, bloqueo y desbloqueo | Ciclo `s2idle` registrado por el kernel. El contador de éxito pasó de 1 a 2. El shell informó bloqueado tras despertar y desbloqueado tras la intervención de Dilan. |
| Dashboard y editor de widgets | Ambos abrieron y volvieron a cerrar en el shell instalado. |

Queda pendiente medir la latencia de primer fotograma, ampliar la cobertura
física de Washi y Kurogane a otras superficies y completar, entre otros,
los casos de privacidad y consumo de bloqueo. HDMI y emparejamiento
Bluetooth quedaron sin ejecutar por falta de equipo disponible. EQ y CAVA
siguen fuera de la prueba en vivo. El escalado mixto se omitió por decisión de
Dilan. El veredicto sigue siendo **DONE_WITH_CONCERNS**.
