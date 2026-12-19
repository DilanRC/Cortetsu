# Cortetsu 4.0 · F4 triaje de las 156 filas «Escalado mixto, energía y experimentos»

Base: `main` en `7ffbcd86`. Dilan excluyó la F4 en la F0 y el 2026-12-18 decidió hacerla. Este triaje no implementó nada: relee las 20 filas P0/P1 contra el código y clasifica las 136 P2/P3 con reglas reproducibles. Las decisiones se regeneran en la columna `estado_f4` de la matriz con [estado-fases.py](estado-fases.py) (diccionarios `F4` y `F4_MANUAL`, y la función `classify_f4` de [triage_reglas.py](triage_reglas.py)), que `scripts/verification/check-docs.py --check` vigila.

## 1. Resumen

- Las 156 filas son «Experimento». Ninguna es una brecha de escalado mixto ni de energía: son funciones de terceros (auriculares, VPN, cuotas de IA, UPS) que el plan agrupó en F4 por ser experimentales.
- De las 20 P0/P1, ninguna es VIABLE ni FÍSICA. 18 se rechazan y 2 ya están cubiertas. Las razones: servicio externo con credencial (7), hardware o software ausente en el HP Victus (9), riesgo sin owner (2).
- Los dominios que dan nombre a la fase sí tienen brechas, pero salen del código y de los criterios del plan, no de estas filas: el arnés anidado y el realm solo prueban escala 1 (`scripts/integration/launcher_harness.py:118-120`, `docs/AGENT_REALMS.md:209`), y `cortetsu/modules/BatteryMonitor.qml` no se rearma tras reanudar (sección 3).
- `docs/CONTINUATION.md:60` sigue diciendo «Fuera de alcance por decisión de Dilan: escalado mixto y umbrales de energía». Esa línea ya no es cierta; este triaje no la edita por quedar fuera de los archivos asignados.
- Se proponen 6 incrementos (sección 4). I-1 e I-2 se prueban solo en el arnés; I-3 se prueba en el arnés y se cierra con HDMI real; I-4, I-5 e I-6 necesitan a Dilan presente (tapa, batería, HDMI).

Límite: el veredicto sale de leer el código de `7ffbcd86` y buscar con grep. No se ejecutó ninguna prueba de hardware ni se tocó la sesión real. Las 136 P2/P3 no se leyeron una a una: la clasificación es una heurística por texto (ver sección 3).

## 2. Las 20 filas P0/P1, una por una

Veredictos: VIABLE (se puede construir y probar), YA_CUBIERTA, RECHAZAR, FÍSICA (exige a Dilan presente). Cuenta: VIABLE 0, YA_CUBIERTA 2, RECHAZAR 18, FÍSICA 0.

| ID | Pri. | Veredicto | Motivo y evidencia | Prueba |
|---|---|---|---|---|
| EXH0042-cutemonitor-ups-04 | P0 | RECHAZAR | El portátil no tiene UPS; autoprueba y mute alteran un dispositivo ausente. `cortetsu/services/Connectivity.qml` no tiene owner de NUT. | Mocks de `upsc` en arnés; sin dispositivo no hay nada que validar |
| EXH0042-claude-operator-02 | P0 | RECHAZAR | Cuota del proveedor con credencial bearer. Requiere autorización de API de Dilan. | Arnés con servidor falso |
| EXH0043-binance-02 | P0 | RECHAZAR | Claves de un exchange en Secret Service; requiere autorización de API y política de solo lectura. | Arnés con keyring falso |
| EXH0043-keymap-03 | P0 | YA_CUBIERTA | `cortetsu/keyboards` escribe atómico, valida con `luac`, recarga y relee `hyprctl binds -j` o restaura el snapshot (`docs/KEYBINDS.md`). | `scripts/features/eval-keybind-editor.py` |
| EXH33-kwallet-secrets-01 | P1 | RECHAZAR | El equipo usa gnome-keyring y `cortetsu-prompter` ya responde sus diálogos (`docs/SECRET-PROMPTS.md`); no hay kwalletd6. | Mocks de D-Bus |
| EXH36-sony_headphones-02 | P1 | RECHAZAR | Protocolo RFCOMM de ingeniería inversa; sin auriculares Sony. `cortetsu/services/ConnectivityBluetooth.qml` no controla ANC. | Exige el dispositivo |
| EXH0040-opencodex-bar-01 | P1 | RECHAZAR | Cuotas por servicio remoto con token; sin owner de cuotas. | Servidor falso |
| EXH0040-gocryptfs-01 | P1 | RECHAZAR | Passfile y `fusermount`; Cortetsu no tiene owner de filesystem ni secretos y gocryptfs no está en uso. | Fake FS |
| EXH0041-wireview-pro-ii-02 | P1 | RECHAZAR | Escribe ventilador y fallos de una tarjeta ausente; `cortetsu/modules/hardware/HardwareTelemetry.qml` es solo lectura. | Exige el dispositivo |
| EXH0041-herdr-04 | P1 | RECHAZAR | herdr no está instalado; matar o borrar sesiones externas no tiene owner. | Mock de CLI |
| EXH0041-motionpaper-05 | P1 | YA_CUBIERTA | Orbital pausa con batería, pantalla completa, bloqueo y contexto (`cortetsu/desktop-runtime-rs/src/orbital_session.rs`, `pause_reason`; `cortetsu/modules/wallpaper/SteamPlayback.qml`) y fija fps. Falta medir vatios con batería: incremento I-5. | Pruebas de `orbital_session.rs` |
| EXH0042-claudecode-02 | P1 | RECHAZAR | Agrega transcripciones privadas con `curl` y credenciales; sin owner. | Fixtures de historial |
| EXH0042-soundcore-buds-01 | P1 | RECHAZAR | Depende de openscq30 y de un modelo ausente. | Exige el dispositivo |
| EXH0042-shipyard-03 | P1 | RECHAZAR | El socket de docker equivale a root; docker no se usa. | Daemon simulado |
| EXH0042-headroom-01 | P1 | RECHAZAR | Endpoints no documentados con OAuth y CLI de terceros; requiere autorización de API. | Host falso |
| EXH0043-ruh-vpn-03 | P1 | RECHAZAR | Kill switch con `nft` y `pkexec` puede cortar la red del portátil. `cortetsu/services/VPN.qml` solo conmuta proveedores ya configurados. | Exige un espacio de red aislado |
| EXH0043-global-menu-01 | P1 | RECHAZAR | Hyprland no expone menú global y no hay consumidor en la barra. | Spike sin superficie |
| EXH0043-nectarlink-02 | P1 | RECHAZAR | Acciones de teléfono sin segundo factor ni dispositivo. | Servidor local falso |
| EXH0043-localsend-plus-03 | P1 | RECHAZAR | Multicast de LocalSend, que no está instalado. | Fixtures |
| EXH0043-wallpaper-station-05 | P1 | RECHAZAR | Orbital es el único owner de fondos animados (`cortetsu/desktop-runtime-rs/src/orbital_session.rs`, trait `Backend` con un solo motor) y ya limita fps, escala y pausa a pantalla completa; awww sería un segundo motor. | Autotest del plugin |

Control de las cifras: servicio externo con credencial: claude-operator, binance, opencodex-bar, claudecode, headroom, nectarlink, kwallet (7). Hardware o software ausente: cutemonitor-ups, sony, soundcore, wireview, herdr, gocryptfs, shipyard, localsend, wallpaper-station-05 (9). Riesgo sin owner: ruh-vpn-03, global-menu-01 (2).

## 3. Las 136 P2/P3 por reglas

`classify_f4` asigna un dominio (solo por plugin y función) y el primer veredicto que coincide: otro compositor, hardware ausente, API externa, ejecución libre, candidata del dominio u opcional de F5. Es una heurística por texto con falsos positivos conocidos, por ejemplo palabras como «river» o «sudo» que activan NO_APLICA o DESCARTAR_POLITICA sin serlo. Nueve filas se leyeron a mano (`F4_MANUAL`).

Agrupación por la columna `estado_f4` (filas con `fase_candidata=F4` y prioridad P2 o P3):

| Dominio y veredicto | Filas |
|---|---:|
| display · CANDIDATA_F4 | 7 |
| display · NO_APLICA_HW | 2 |
| display · REQUIERE_AUTORIZACION_API | 4 |
| energía · CANDIDATA_F4 | 1 |
| energía · NO_APLICA_HW | 1 |
| energía · REQUIERE_AUTORIZACION_API | 1 |
| manual (nueve leídas) | 9 |
| otros · OPCIONAL_F5 | 62 |
| otros · REQUIERE_AUTORIZACION_API | 28 |
| otros · NO_APLICA_HW | 15 |
| otros · NO_APLICA | 5 |
| otros · DESCARTAR_POLITICA | 1 |
| Total | 136 |

Las ocho candidatas que quedan (display: CONT-wallpaper_depth-01, EXH29-ncs-visualizer-01, EXH36-keyboard-04, EXH38-desktop-lyrics-02, EXH0042-logonbox-04, EXH0043-wallpaper-deck-02, EXH0043-wallpaper-station-08; energía: CCUSAGE-01) son mejoras de aspecto o de fuente de datos sin brecha de escala o energía demostrada. No entran en los incrementos; pasan a F5 si Dilan las adopta.

Las nueve filas leídas a mano: SPL-01 (rechazada en F3), CONT-mpvpaper-01 (Orbital ya elige calidad por monitor con `qualityFor` en `cortetsu/services/Orbital.qml`), EXH0040-gslapper-02 (un solo motor), EXH0043-pixel-shift-02 y EXH0041-als-brightness-02 (sin panel OLED ni sensor de luz), y las cuatro que alimentan los incrementos: EXH38-mango-displays-03, EXH39-tablet-display-01, LID-01 y EXH0041-beszel-desktop-03.

## 4. Incrementos propuestos

Orden de ejecución: I-1, I-2, I-3, I-4, I-5, I-6. Todos tienen reversión por `git revert` salvo donde se indica; ninguno cambia el layout sellado ni la política de logind.

| ID | ID fuente | Qué cambia | Prueba funcional | Criterio de aceptación | Criterio de parada | Reversión | Sesión física |
|---|---|---|---|---|---|---|---|
| I-1 | Sin fila propia: criterio F4 del plan (escalado mixto); contexto IIO-01, NWD-01 | El arnés anidado crea las salidas headless con escala distinta (por ejemplo 1 y 1,5 o 2) mediante una variable de entorno nueva junto a `CORTETSU_TEST_HUB_MIXED`. Una prueba compara la geometría de las capas del Hub, el OSD, el launcher y el Overview con el tamaño lógico de cada monitor. | Con dos salidas a escalas distintas, `hyprctl -j layers` y los `inspect` de las superficies muestran cada capa dentro de su monitor y sin recortes; control rojo: forzar un ancho en píxeles físicos debe fallar. | Las cuatro superficies caben y el texto no se corta en ambas escalas; la prueba pasa dos veces seguidas. | Si Hyprland headless no admite escala fraccional estable, o si la prueba es intermitente (1 de 3), se detiene y se documenta el límite. | `git revert`; la variable es opcional y no afecta a otras pruebas. | No |
| I-2 | EXH0041-beszel-desktop-03 (solo el principio); BATW-01 y BPM-02 de F0 | Extraer a `cortetsu/modules/BatteryPolicy.js` la decisión de batería crítica (hoy `percentage <= 3` suelto en `cortetsu/modules/BatteryMonitor.qml`) y rearmarla con `CortetsuSession.resumed` cuando sigue en 3 % o menos con batería. Hoy `criticalNoticeSent` solo se limpia al conectar el cargador, así que tras una suspensión por batería crítica la siguiente reanudación a 3 % ya no duerme el equipo. | Prueba de nodo (`cortetsu/tests/test-battery-policy.node.js` ampliada) con casos: cruza 3 %, reanuda a 3 % con batería (rearma), reanuda con cargador (no), lectura -1 o sin batería (no). Control rojo: sin el rearme la prueba falla. | La reanudación a 3 % o menos con batería vuelve a avisar y dormir una vez; con cargador no. Sin duplicar avisos en un mismo ciclo. | Si `resumed` se emite varias veces por ciclo y no hay forma de coalescerlo, o si la prueba exige cambiar `CortetsuPower`, se detiene. | `git revert`. | No para la lógica; la confirmación con batería real es parte de I-5 |
| I-3 | EXH38-mango-displays-03, EXH39-tablet-display-01 (solo el espejo) | Duplicación explícita de una salida en `cortetsu/services/DisplayTransaction.qml` con el parámetro `mirror` de Hyprland: origen y destino visibles, vista previa y reversión automática como el resto de cambios. | En el realm con dos salidas headless: duplicar, ver el estado en `cortetsu/hardware-runtime-rs/src/display.rs` y revertir por temporizador; control rojo: un destino inexistente se rechaza antes de aplicar. Al cierre, con HDMI real. | Tras confirmar, ambas salidas muestran el mismo contenido; sin confirmar, vuelve a la disposición anterior en el plazo; el solapamiento ya no se trata como espejo accidental. | Si la reversión falla una vez, o si el espejo no sobrevive a un hotplug de HDMI, se detiene la promoción. | `git revert` y `hyprctl reload`; la disposición queda en el store de presets. | Solo el cierre (HDMI) |
| I-4 | LID-01 | Estado de solo lectura en Ajustes › Energía de qué hace la tapa (logind `HandleLidSwitch` y su variante con monitor externo) y de los inhibidores activos. No cambia la política de logind. | Prueba con `busctl` y `loginctl` falsos: valores `suspend`, `ignore`, desconocido y consulta sin respuesta (debe decir «desconocido», no «suspende»). | La página muestra el comportamiento real o «desconocido»; nunca presenta «ignora» sin haberlo leído. | Si leer la política exige privilegios, se detiene. | `git revert`. | Sí: cerrar la tapa con HDMI conectado, con Dilan presente |
| I-5 | EXH0041-motionpaper-05 (medición) | Script de medición con batería: muestrea vatios de `/sys/class/power_supply` en tres estados (reposo, Orbital activo, Orbital pausado) y guarda el JSON en `~/.local/state`. Reutiliza el estilo de `scripts/verification/idle-baseline.py`. | En el arnés, con un `power_supply` simulado: parseo, estado sin batería y muestras vacías. En físico: tres corridas de 5 minutos. | Registro de dispersión entre corridas; si supera el umbral acordado, el resultado es «no concluyente» (criterio del plan). | Si el equipo no expone `power_now` ni corriente y tensión, se detiene y se declara. | Archivo nuevo y borrable; no toca el shell. | Sí: desenchufado, Dilan presente |
| I-6 | IIO-01, KAN-01, NWD-01 (F3, sin brecha) | Matriz física de escalado mixto con HDMI: la lista de comprobaciones de `docs/PHYSICAL_QA.md` ejecutada con I-1 sobre las salidas reales (eDP-1 y HDMI-A-1 a escalas distintas), con hotplug y reversión. | I-1 sobre las salidas reales, más desconectar y reconectar HDMI. | Sin superficies recortadas ni desplazadas; las preferencias por pantalla se conservan tras el hotplug (ADR-010). | Si falla la reversión, la recuperación o la UX, o se supera un presupuesto aprobado, se detiene la promoción (criterio de salida de la F4). | Restaurar la escala anterior con `cortetsu` o `hyprctl`; la prueba no deja estado. | Sí: HDMI y, si se desea, escala fraccional |

Fuera de la lista, a propósito: las 18 filas P0/P1 rechazadas, las 33 filas P2/P3 que piden API externa (28 de otros dominios, 4 de display y 1 de energía), y las candidatas de aspecto. La decisión sobre servicios con API externa es de Dilan, no de la fase.

## Estado de los incrementos

Un commit por incremento, en el orden I-2, I-1 (pedido así: I-2 se prueba con una función pura y no necesita compositor). I-3 a I-5 siguen sin empezar; I-6 solo tiene el hallazgo de Ajustes.

| ID | Estado | Evidencia |
|---|---|---|
| I-2 | Hecho en el arnés; sin batería real | `BatteryPolicy.criticalDue(percent, noticeSent)` (pura) y, en `BatteryMonitor.qml`, un `Connections` sobre `CortetsuSession.resumed` que rearma si no hay una suspensión pendiente (`if (!criticalSleep.running) criticalNoticeSent = false; inspect()`), y `criticalSleep.stop()` al enchufar el cargador (si enchufa en los 5 s ya no suspende). Pruebas: `cortetsu/tests/qml/policy/tst_BatteryPolicy.qml` (la decisión pura, ejecutada por el runner `policy` de `build-regressions.sh`) y `cortetsu/BatteryMonitorFixture.qml` (fixture de Quickshell registrado en `scripts/cortetsu`, ya no un `tst_*.qml`: el monitor importa `Quickshell`, que `qmltestrunner` no carga). El fixture instancia el `BatteryMonitor` real con un `power` y un `session` falsos (propiedades nuevas `power`, `session` y `send`, por defecto los servicios reales) y comprueba: reanudar a 3 % con batería vuelve a avisar y arma el temporizador; `resumed` repetido con el temporizador corriendo no duplica; enchufar lo detiene; reanudar con cargador, a 40 % o con lectura -1 no avisa. Controles rojos medidos: sin el rearme falla «resume at 3%: notices=1»; sin `criticalSleep.stop()` falla «the charger did not cancel the pending sleep». Límite: el fixture simula la suspensión con `stopSleepForTest()` y no espera los 5 s ni llama a logind. Sin verificar: reanudación real a 3 % con batería (I-5). |
| I-1 | Hecho en el arnés; sin salidas reales | `CORTETSU_TEST_SCALES` (por ejemplo `1,1.5`) en `Session.apply_scales` de `launcher_harness.py`, y `scripts/features/test-mixed-scale-nested.py` en `nested-regressions.py`. Compara, en cada salida headless, las capas `cortetsu-*` de `hyprctl -j layers`, `miniOsd placement` y `overview inspect` con el tamaño lógico (físico / escala): capas dentro de la salida, launcher y Overview la cubren exacta, Hub sin tocar los lados y apoyado abajo, área del OSD igual al tamaño lógico y sin pisar el Hub, tarjetas del Overview dentro del ancho. Control rojo en la misma ejecución: la misma comparación con el tamaño físico falla en la salida escalada en las cuatro superficies (Hub, launcher, Overview y OSD); solo cuenta como fallo la excepción `GeometryMismatch`, un tiempo de espera agotado hace fallar la prueba. Resultados: `1,1.5` pasa dos veces seguidas y `1.25,2` una vez. Hallazgo del criterio de parada: Hyprland sí admite escala fraccional estable, pero reajusta una escala que deja un tamaño lógico fraccionario (1280x720 a 1,5 volvía como 1,6), así que el arnés usa 1920x1080 para las salidas escaladas. Límites: no mide texto cortado (solo geometría de capas y rectángulos), ni la matriz de escalas completa (solo 1, 1,25, 1,5 y 2), ni salidas reales (I-6). Hallazgo fuera de alcance: con una ventana abierta el Overview registra «Binding loop» en `WindowCard.qml` (`sourceSize.height` de dos `Image`), también a escala 1; la prueba los cuenta y no los trata como fallo. |
| I-6 | Hallazgo y arreglo en el arnés; matriz física pendiente | Con HDMI-A-1 a 1920x1080 y escala 1,25 (lógico 1536x864), Ajustes se dibujaba más grande que el monitor y se cortaba abajo. Causa raíz: `cortetsu/modules/SettingsHost.qml` fijaba `implicitWidth: 1368` e `implicitHeight: 900` en el `FloatingWindow`, sin tener en cuenta el tamaño lógico de su pantalla (900 > 864; también 1368 > 1280 a escala 1 en un 1280x720). Es la única ventana flotante: Fondos y Hardware son capas retenidas que Hyprland ya ajusta. Arreglo: el tamaño preferido se limita a `modelData.width/height` (lógico) menos 48 px por lado, y los mínimos se limitan al tamaño resultante. Prueba: `test-mixed-scale-nested.py` abre Ajustes, el gestor de fondos y Hardware en cada salida y comprueba que su rectángulo cabe en el lógico. Sin el arreglo falla (`Ajustes 1962,-101 1368x900 sale de HEADLESS-1 (1536x864 ...)` a 1,25 y 1,5); con él pasa a 1,1.25 y 1,1.5. Sin verificar: la matriz con HDMI real y hotplug sigue pendiente. **Segundo hallazgo (vista previa de pantalla).** Aplicar HDMI-A-1 a escala 1,5 con eDP-1 en x=1280 (o 1,25 y x=1536) dejaba en Hyprland un aviso persistente «El monitor HDMI-A-1 se superpone con otros monitores». Causa raíz: `execute` de `cortetsu/hardware-runtime-rs/src/display.rs` enviaba un `hyprctl eval` por monitor y Hyprland reordena tras cada uno (`checkOverlapsAndNotify`); con eDP-1 primero pasaba por eDP-1 en 1280 con HDMI-A-1 aún de 1920 lógicos. Arreglo: `eval_batches` junta todas las reglas `hl.monitor` en un solo `eval`, también en `restore_original` (reversión y recuperación). Medido en un Hyprland anidado con dos salidas headless (`test-display-monitor-batch-nested.py`): un eval por monitor con eDP primero registra el solape, un solo eval con ambas reglas no, ni en la ida ni en la vuelta. Regresión Rust `monitor_changes_never_pass_through_an_overlapping_layout` (1,5/x=1280 y 1,25/x=1536, aplicar y revertir); sin el arreglo falla en el paso 0. Sin verificar: HDMI real y que el aviso desaparezca de la sesión de Dilan (el aviso ya mostrado no se retira solo; recargar Hyprland). |

## Qué queda sin verificar

- Ninguna de las 136 P2/P3 se leyó una a una; la heurística tiene falsos positivos en NO_APLICA y DESCARTAR_POLITICA.
- Hyprland headless acepta escala fraccional estable si el tamaño lógico es entero (medido en I-1: 1, 1,25, 1,5 y 2); no se midió si `mirror` sobrevive a un hotplug (I-3).
- La afirmación sobre la reanudación de I-2 sale de leer `cortetsu/modules/BatteryMonitor.qml` y `cortetsu/services/CortetsuSession.qml`; no se reprodujo con una batería real.
- Con HDMI desconectado en la sesión real, `docs/PHYSICAL_QA.md` ya marca HDMI como NOT_TESTED en varios puntos.

## Reversión del triaje

`git revert` del commit deja la matriz como estaba: el cambio es la columna `estado_f4`, los diccionarios `F4` y `F4_MANUAL` de `estado-fases.py` y la función `classify_f4`. `python3 docs/roadmap/4.0-borrador/estado-fases.py --check` y `python3 scripts/verification/check-docs.py --check` deben pasar.

**I-6, sesión física del 2026-12-19 (HDMI-A-1 real, Dilan presente).** HDMI a 1,25 y 1,5 por `cortetsu-display-transaction preview` con reversión automática: Hub, OSD, launcher, Overview y Ajustes caben en el tamaño lógico; `layoutAudit` sin hallazgos. Tras agrupar las reglas en un solo `eval`, 0 `checkOverlapsAndNotify` en el log de Hyprland. Hotplug: desconectar y reconectar el HDMI conserva posición, modo y escala 1; Orbital vuelve a reproducir en el HDMI solo. El hotplug destapó un `TypeError` en `cortetsu/modules/SettingsHost.qml` (pantalla nula durante la desconexión), corregido con un valor por defecto. Sin verificar: hotplug con el HDMI a escala fraccional y la tapa (I-4).

**I-5, medición desatendida del 2026-12-19** (batería, HDMI conectado, puntero quieto, sin agentes ni gate; 75 muestras de `power_now` cada 2 s por tanda). Orbital activo en HDMI: 52,75 W (±0,66). Detenido: 25,93 W (±0,73). Activo de nuevo tras `orbital replay`: 34,82 W (±0,33). Resultado **no concluyente** según el criterio del plan: las dos tandas «activo» difieren 18 W, más que la dispersión dentro de cada una. Lo firme: detenido cuesta unos 26 W en este equipo y Orbital activo añade entre 9 y 27 W según la corrida. Sin explicar: por qué la primera corrida activa gastó más (el reproductor llevaba más tiempo vivo; la segunda arrancó por IPC).

**I-6, desconexión con escala fraccional (2026-12-19).** HDMI a 1,25 confirmado (no persistente) y desconectado y reconectado: vuelve a 1,25 en x=0 con eDP-1 en x=1536; fondo y Hub de cada salida al tamaño lógico; `layoutAudit` sin hallazgos; sin `TypeError` en el journal; 0 `checkOverlapsAndNotify`; Orbital pasa por «preparing» y vuelve a «active» en el HDMI. Restaurado después a escala 1 por la misma transacción, también sin solapes. I-6 queda cerrado.

**I-4, observación física de la tapa (2026-12-19, solo lectura).** logind: `HandleLidSwitch=suspend`, `HandleLidSwitchExternalPower` vacío (hereda), `HandleLidSwitchDocked=ignore`; Hyprland no tiene regla de tapa. Sin HDMI: cerrar suspende tras el bloqueo de Cortetsu y la reanudación vuelve con eDP-1 encendida y el foco en ella. Con HDMI: `Docked=true`, no suspende, pero eDP-1 sigue encendida con su workspace (1) y **el foco se queda en la pantalla cerrada** durante los 2 min observados (HDMI-A-1 en WS 11). Hallazgo: con la tapa cerrada y monitor externo, las ventanas nuevas y el teclado van a una pantalla que no se ve. Pendiente: la página de solo lectura de I-4 y, aparte, decidir si Cortetsu apaga eDP-1 y mueve el foco al cerrar la tapa con monitor externo.
