# Cortetsu 4.0 · F0 inventario y brechas

Base: `main` en `63cbc102`, rama `claude/cortetsu-4-0-0a8947`. Alcance decidido por Dilan: F0, F1, F2, F3 y F5. **F4 (escalado mixto y energía) queda excluida**; sus 156 filas se marcan `EXCLUIDA_F4` salvo la relectura de `SPL-01`.

> Nota 2026-12-18: Dilan reabrió la F4. Las 156 filas conservan `EXCLUIDA_F4` en `estado_f0` como registro histórico; su triaje vigente está en `estado_f4` y en [F4-triaje.md](F4-triaje.md).

## Decisiones arquitectónicas: plan frente a código

| Decisión del plan r1 | Existe en HEAD | Brecha | Evidencia | Cierre en esta rama |
|---|---|---|---|---|
| IPC v1 de solo lectura con sesión y época | `cortetsu/protocol/ipcv1/` (hello, negociación, RPC acotado, framing) y `daemon/` (bloqueo de sesión, época exacta) | Ninguna funcional | `TestSessionIsolation`, `TestSeparateUnixSessionsNoPrivilegeEscalation`, `TestEpochIsExactInQMLAndSessionLockExclusive` | — |
| Estado ready/stale visible | `CortetsuPolicyBridge.qml` (`READY`/`STALE`/`OBSERVING` desde `stream_stale`) y `AutomationSection.qml` («Esperando información actualizada») | Ninguna | `scripts/features/test-cortetsu-v2-bridge-runtime.py` | — |
| Resnapshot tras reconexión | `failConnection()` vacía el snapshot; `hello_ack` vuelve a pedir `snapshot.get` | Ninguna | mismo banco, paso 4 (época nueva tras reconexión) | — |
| Rechazo explícito de mutaciones en v1 | `ParseRequest` solo admite `snapshot.get`, `catalog`, `explain.get`, `policy.simulate` | Solo una muestra probada | `TestRequestReadOnlyContracts` | **F1:** `TestV1RejectsEveryMutatingOperation` cubre apply, preview, revert, activate, enable/disable, set, rollback y migración |
| Controles manuales con Go detenido | Owner Rust (`cortetsu-notifications-rs`) no depende del coordinador | Sin prueba | `test-active-policy.py` solo comprobaba el override con Go vivo | **F1:** el banco cambia DND a mano con el coordinador muerto y comprueba que el reinicio no lo pisa |
| Autoridad por recurso | Owners Rust (GameMode compare-and-restore, notificaciones, display), `policy`/`coordinator` con consentimiento, `policyaudit` | Ninguna nueva | `integration/ownership_test.go`, `test-active-policy.py` | — |
| Identidades independientes | SemVer en `Cargo.toml`, `BUILD_ID` por generación, `schema` por formato, `version.major/minor` en IPC | Ninguna | `system.rs::validate_shell`, `ipcv1/protocol.go::checkVersion` | El motor F2 identifica el formato solo por su discriminador |
| `SYSTEM.json` schema 1→2 | El instalador conserva el schema 1 y crea un checkpoint schema 2 con `legacySourceSystem` | Ninguna en generaciones selladas | `cortetsu/rescue/tests/native_generation.rs`, `docs/migration/NATIVE-RUNTIME.md` | — |
| Migración por formato con registro por owner | Migraciones ad hoc en `platform-rs/src/migrations.rs` (backup sin hash, sin journal) | **Brecha** | — | **F2:** `cortetsu/platform-rs/src/formats.rs` |

## Relectura de filas «Revisar» y `YA_EXISTE→ADAPTAR`

Las 31 filas «Revisar» y las 20 reclasificadas son 48 únicas (UMB-01, SPWS-02 y KBD-01 están en ambos grupos). La columna `estado_f0` de la matriz registra el veredicto y su evidencia; `estado-fases.py` la regenera.

| Veredicto | Filas | Significado |
|---|---:|---|
| `SIN_BRECHA` / `YA_EXISTE` | 24 | Se cierran sin código. Incluye los dos selectores por portal, cubiertos por el portal FileChooser propio. |
| `BRECHA` | 9 | UMB-02, XWAY-02 y SPWS-03 comparten causa: Quickshell no reconecta el socket de eventos y el shell solo detecta la pérdida. HSM-01, HLS-01, SCR-01, HMIN-02 e IIO-01 son funciones ausentes. |
| `POR_VERIFICAR` | 9 | Hay código pero falta la prueba que acredite el criterio. |
| `SOLO_IDEA` | 5 | Niri o Sway: solo comportamiento, sin compositores nuevos. |
| `DESCARTAR` / `DESCARTAR_POLITICA` | 2 | AGY-01 exige lanzar un CLI con argumentos configurables: prohibido por la política de catálogo cerrado. |
| `EXPERIMENTO` | 1 | SPL-01. |

Límite: el veredicto proviene de lectura de código en HEAD, no de prueba funcional. `POR_VERIFICAR` lo dice de forma explícita.

## Línea base en reposo

Banco nuevo, de solo lectura: `scripts/verification/idle-baseline.py` (CPU por `usage_usec` del cgroup de `cortetsu-shell.service`, cambios de contexto por segundo de todas las tareas como aproximación de wakeups, PSS del `qs` principal procesos lanzados y, desde la fase 1 de QML Next Generation, GPU por sysfs: ver [qml-next-f1-auditoria.md](qml-next-f1-auditoria.md)). No envía teclas, señales ni IPC.

Sesión real del 2026-12-07, HP Victus, sin superficies abiertas a propósito, n = 5 ventanas de 60 s:

| Métrica | Mediana | p95 | Mín–máx |
|---|---:|---:|---|
| CPU del shell (ms/min) | 409 | 1.066 | 219–1.066 |
| Wakeups/s (cambios de contexto) | 147 | 373 | 103–373 |
| PSS de `qs` (MiB) | 557 | 560 | 499–560 |
| Procesos lanzados por ventana | 0 | 1 | 0–1 |

Esa primera corrida **no fue concluyente**: hubo compilaciones y pruebas en paralelo, y la dispersión de CPU (×5) superaba cualquier umbral relativo.

Corrida válida del mismo día, tras `cortetsu shell restart`, 5 minutos de asentamiento y sin cargas en paralelo (una corrida intermedia se descartó porque la suite completa coincidió con ella y su p95 de CPU doblaba la mediana):

| Métrica | Mediana | p95 | Mín–máx |
|---|---:|---:|---|
| CPU del shell (ms/min) | 97 | 109 | 83–109 |
| Wakeups/s (cambios de contexto) | 41 | 44 | 36–44 |
| PSS de `qs` (MiB) | 559 | 560 | 559–560 |
| Procesos lanzados por ventana | 0 | 0 | 0–0 |

El PSS de 559 MiB no es una regresión demostrada. Una hora después, sin cambios en el shell, el mismo proceso daba 373 MiB de PSS y 79 MiB en swap: el PSS total cambia con la presión de memoria, porque las páginas que pasan a swap salen de él y las de bibliotecas se reparten de nuevo. Por eso no se compara con los 232 MiB de la revisión 2.1, medidos justo tras un `shell reload`. El banco separa ahora el heap propio del shell (`own_heap_mib` = Pss_Anon + SwapPss, independiente de lo que corra al lado: 308 MiB) de la parte de archivos (`pss_file_mib`: 143 MiB, de los que unos 67 MiB son las dos pilas gráficas cargadas, NVIDIA y Mesa/LLVM). El umbral de memoria de 4.0 se fija sobre `own_heap_mib` cuando exista una segunda corrida que lo confirme; saber qué ocupa ese heap requiere un perfil con heaptrack sobre una instancia aislada, no sobre el shell real.

La latencia de apertura no se volvió a medir, porque abrir superficies en la sesión real roba el teclado. Siguen como referencia las cifras del 2026-12-04 en `docs/PERFORMANCE.md` (OSD 17,5–20 ms y bloqueo 83 ms hasta el primer fotograma, medianas de 10).

## Umbrales

Umbrales de reposo confirmados con la corrida válida, como techo de regresión para 4.0: CPU del shell ≤ 150 ms/min de mediana, wakeups ≤ 60/s de mediana, 0 procesos lanzados por minuto en reposo. Para PSS no se fija umbral mientras la incidencia esté abierta; el plan r1 conserva el suyo. Una corrida solo vale si el p95 de CPU y de wakeups no supera el doble de la mediana. Repetir con `scripts/verification/idle-baseline.py -n 5 --seconds 60` tras un reinicio del shell y sin cargas en paralelo.

## Qué queda

- F1 cerrada: las cinco condiciones de salida tienen prueba.
- F2 cerrada como motor y contrato con fixtures (`cortetsu/platform-rs/src/formats.rs`). Ningún owner mutable tiene hoy un formato schema 2; la adopción se hará por formato cuando lo necesite. Conectarlo a las generaciones selladas de `SYSTEM.json` crearía un segundo escritor. Las migraciones ad hoc de `cortetsu/platform-rs/src/migrations.rs` (Caelestia → Cortetsu) no tienen discriminador de schema; se retiran cuando ningún equipo conserve configuración Caelestia, no se portan al motor. `preferences.json` aplica ya el principio de formato futuro: con un `schema` distinto de 1 se lee y nunca se reescribe.
- F3, tres lotes integrados:
  - Lote 1: TR-01/TR-03 (búsqueda de archivos del launcher).
  - Lote 2: UMB-02. Cuando Cortetsu detecta que perdió el stream de eventos de Quickshell, abre su propio lector de `.socket2` (`cortetsu/modules/CortetsuHyprEventStream.qml`), que reconecta con backoff, sube la época y rehace la instantánea completa. `cortetsu-shell inspect` lo expone como `fallback_connected` y `fallback_epoch`. El lote 4 completa XWAY-02 y SPWS-03.
  - Lote 3: XWAY-01 (protocolo y tamaño desconocido en la ficha de ventana), PMAN-03 (resultado real de `kill`), SYSUP-03/SHL-01/ARCHAUD-02 (errores por fuente, Flatpak, resultado parcial nunca «al día»), LID-02 (el inhibidor de suspensión se relanza).
- Límite de UMB-02: la detección de pérdida sigue dependiendo de un dispatch de workspace propio (sin sondeo en reposo). El lector se probó contra un servidor falso, no contra una pérdida real del stream de Hyprland.
  - Lote 4: DND-01 (No molestar mientras se comparte pantalla, regla del coordinador bajo el mismo consentimiento del dominio Hyprland). El coordinador cuenta los compartires activos, porque se pueden compartir a la vez un monitor y una ventana. Al perder el stream olvida la cuenta: un compartir que terminó sin verse no deja DND puesto para siempre, y uno que sigue activo no se ve hasta su siguiente evento. Quien tenga su propio `~/.config/cortetsu/coordinator/rules.json` conserva su catálogo y no recibe la regla nueva: debe añadir `screencast-dnd-on` y la condición `screencast_active=false` en `fullscreen-dnd-off` a mano, MIC-03 (cambio de dispositivo de audio confirmado por readback), XWAY-02 (época por resnapshot) y SPWS-03 (freshness por monitor: hora del último evento que nombra al monitor —foco, alta, workspace movido a él— o del último resnapshot, que además poda los monitores retirados), visibles en `cortetsu-shell inspect`.
- Filas P0/P1 sin cerrar: 427 `NUEVA_CAPACIDAD` (Cortetsu no tiene el owner; construirlas es decisión de producto). Ninguna otra fila P0/P1 queda abierta.
- F5:
  - Triage: las 493 filas P2/P3 de interés quedan `OPCIONAL_F5`, a la espera de que Dilan elija cuáles adoptar; 113 filas de clase «Descarte» quedan `DESCARTADA`.
  - Licencias: los 10 archivos nuevos de la rama son código propio, sin copia de terceros; `docs/PROVENANCE.md` no necesita entradas. Toda adopción futura sigue `politica_licencia` de su fila (8 filas solo-idea por incompatibilidad, 1 AGPL).
  - Accesibilidad: los textos nuevos usan los componentes existentes (`SettingActionRow`, `Detail`), sin controles nuevos ni foco propio.
  - Despliegue reversible: ensayado en un worktree temporal; `git revert --no-edit 63cbc102..HEAD` deja el árbol idéntico a la base (diff vacío). Esta rama no instala nada: la instalación y su rollback por generación los decide Dilan.

## Triage de NUEVA_CAPACIDAD y OPCIONAL_F5 (2026-12-07)

La columna `veredicto_4_0` clasifica las filas pendientes (920 al empezar) con las reglas de `triage_reglas.py` (la primera que coincide gana). `estado-fases.py --check` forma parte de `check-docs.py`: falla si la matriz no está regenerada o si un owner citado ya no existe.

| Estado F0 | Filas | API externa | Candidata a owner | Sin owner | HW ausente | Otro compositor | Política |
|---|---|---|---|---|---|---|---|
| NUEVA_CAPACIDAD | 410 | 150 | 195 | 16 | 20 | 13 | 16 |
| OPCIONAL_F5 | 491 | 145 | 283 | 19 | 12 | 15 | 17 |

- `REQUIERE_AUTORIZACION_API`: servicio externo, red o credencial. No se construye sin autorización de Dilan por API (AGENTS.md).
- `CANDIDATA_OWNER`: el principio encaja en un owner existente. **No verifica la brecha**: cada fila se relee contra el owner antes de implementarla.
- `SIN_OWNER`: crear el owner es decisión de producto.
- `NO_APLICA_HW`: UPS, Razer, impresoras, Android, sensor de luz u otro hardware ausente en el HP Victus.
- `NO_APLICA_COMPOSITOR`: Niri, Sway, MangoWC u otros sin mención de Hyprland.
- `DESCARTAR_POLITICA`: `sh -c`, `sudo`, ejecutables configurables o plugins ejecutables.

Límite del triage: es textual. Una fila puede caer en una regla anterior por una palabra de sus dependencias (por ejemplo `token`). El error va hacia el lado seguro: pedir autorización de más.

Candidatas por owner: `cortetsu/hardware-runtime-rs/src/hardware.rs` 127, `cortetsu/services/Audio.qml` 34, `cortetsu/modules/IdleMonitors.qml` 34, `cortetsu/services/Players.qml` 34, `cortetsu/services/DisplayTransaction.qml` 25, `cortetsu/modules/utilities` 24, `cortetsu/modules/launcher` 22, `cortetsu/desktop-runtime-rs/src/pomodoro.rs` 18, `cortetsu/modules/launcher/services/Files.qml` 18, `cortetsu/desktop-runtime-rs/src/orbital.rs` 17, `cortetsu/services/Notifs.qml` 14, `cortetsu/desktop-runtime-rs/src/calendar.rs` 12, `cortetsu/services/Connectivity.qml` 12, `cortetsu/modules/clipboard` 11, `cortetsu/services/CortetsuSession.qml` 11, `cortetsu/modules/CortetsuHypr.qml` 10, `cortetsu/desktop-runtime-rs/src/recorder.rs` 10, `cortetsu/services/CortetsuPower.qml` 8, `cortetsu/services/Gpu.qml` 7, `cortetsu/services/Brightness.qml` 7, `cortetsu/desktop-runtime-rs/src/palette.rs` 7, `cortetsu/modules/cheatsheet` 7, `cortetsu/hardware-runtime-rs/src/gamemode.rs` 5, `cortetsu/modules/CortetsuRegional.qml` 4.

Memoria del shell (heap propio 308 MiB): perfilada con heaptrack el 2026-12-07. Detalle en la sección «Perfil de heap».

## F3 lote 5: señales a procesos con identidad comprobada en el momento (2026-12-07)

Relectura de las filas `CANDIDATA_OWNER` de `hardware.rs`. La única brecha real que encontré: `ProcessesPage` validaba el PID contra la última lectura, de hasta un intervalo de antigüedad, y después ejecutaba `kill PID`. Si el PID se reutilizaba en ese hueco, la señal le llegaba a otro proceso.

- `cortetsu-hardware-probe --signal PID:START_TICKS:SEÑAL` relee `start_ticks` en el `/proc` real justo antes de `kill(2)`. Responde `sent`, `denied`, `gone` o `replaced`. Solo admite INT, TERM, KILL, STOP y CONT, y rechaza el PID 1.
- `ProcessSignal.outcome` interpreta el JSON del probe. Un PID reutilizado se comunica como tal y no recibe la señal.
- Ventana residual: microsegundos entre la lectura y `kill(2)`. Cerrarla exige `pidfd_send_signal`, que nix 0.30 no expone y que el crate no puede usar porque prohíbe `unsafe` (comentario `ponytail:` en `hardware.rs`).
- Pruebas: `hardware::signal_tests` (un hijo `sleep` real: rechaza el inicio equivocado sin señalarlo, señala con el correcto y después da `gone`) y `tst_ProcessSignal`.
- Filas: `EXH0040-processes-02`, `EXH32-procmon-02` y `CONT-process-monitor-02` integradas; `EXH0040-processes-01` sin brecha (la pausa y el intervalo del detalle ya existen).
- El resto de filas asignadas a `hardware.rs` por la palabra «proceso» pertenecen a otros dominios (agentes, auriculares, VPN). Siguen como candidatas sin verificar; la regla las agrupa por texto, no por owner real.
- Corrección del triage: `rss` ya no cuenta como API externa (es memoria residente), salvo en «rss feed» o «rss remoto».

## F3 lote 6: letras sin búsquedas perdidas ni fallos permanentes (2026-12-07)

Relectura de las filas `CANDIDATA_OWNER` de `Audio.qml` y `Players.qml`. Encontré dos defectos en `services/Lyrics.qml`:

- Si la canción cambiaba mientras otra búsqueda seguía en curso, `startFor` la rechazaba y nada la relanzaba: la canción nueva se quedaba en «cargando» indefinidamente. Ahora, al terminar, se busca la canción actual si todavía lo necesita.
- Un fallo del helper (red caída, salida ilegible) se guardaba como «sin letra» durante toda la sesión. Ahora es un fallo marcado: se reintenta cuando la canción vuelve a sonar pasados 5 minutos, y una respuesta real lo sustituye. Una respuesta vacía válida se conserva como antes.
- La política está en `services/LyricsCache.js` (límite 12, `RETRY_MS`) y la prueba `tst_LyricsCache`, que detecta un cambio del límite de reintento (mutación comprobada). La suite `tests/qml/services` entra en `build-regressions.sh`.
- Fila integrada: `EXH0043-lyrics-carousel-06`. Las demás filas de Audio y Players siguen como candidatas: la mayoría llegaron a esos owners por palabras («audio», «media») y son de alarmas, descargas o auriculares.
- `LyricsCache.js` es un archivo QML nuevo: hace falta `cortetsu shell restart` (la recarga suave no basta).

## F3 lote 7: resultados que se anunciaban sin comprobar (2026-12-16)

Relectura de filas `CANDIDATA_OWNER` P0/P1 de `Notifs.qml`, `modules/clipboard`, `recorder.rs`, `CortetsuSession.qml` y `DisplayTransaction.qml`. Dos defectos, encontrados por el principio de la fila y no por su owner asignado:

- `SYSUNIT-02`: `cortetsu-power-auto-control status` convertía un `systemctl` sin respuesta en `inactive`, y la página de automatización mostraba «Servicio detenido». El estado es ahora `unknown` (`service.known = false`) y la página dice que no pudo comprobarlo.
- `MS-02`: copiar una imagen del historial del portapapeles lanzaba `wl-copy` sin esperar, mostraba «Copiado» y cerraba el panel aunque el archivo ya no existiera. Ahora espera el código de salida; si falla, lo dice y el panel sigue abierto.

## F3 lote 8: una consulta fallida no es una respuesta vacía (2026-12-16)

Relectura de `calendar.rs`, `pomodoro.rs`, `Brightness.qml` y `Files.qml` con el principio de SYSUNIT-02 y ARCHAUD-02. Dos defectos; ninguna fila de la matriz describía el caso concreto, así que no se marca ninguna como integrada.

- Calendario: si un calendario fallaba al sincronizar, la caché se reescribía sin sus eventos y valía 15 minutos. Ahora conserva los eventos que tenía ese calendario y una caché incompleta caduca a los 2 minutos.
- Búsqueda de archivos: `plocate` sale con 1 tanto sin coincidencias como sin base de datos, así que el aviso «El índice de archivos no está disponible» no salía nunca. Se distinguen por stderr.
- Sin brecha: `Brightness.qml` ya muestra el valor releído del dispositivo y `pomodoro.rs` ya escribe bajo lock y de forma atómica.

## F3 lote 9: los seis incrementos del triaje (2026-12-18)

Implementados I-1 a I-6 de `F3-triaje.md`: foco que revalida la ventana (`focusPlan`), `set-enabled` que confirma `is-active`, comprobación única del stream al abrir Overview o el conmutador, aviso de `Apps.launch` fallido, `switchTo` que verifica el índice y badge del conmutador conciliado con Hyprland. Evidencia por incremento en la sección «Estado de los incrementos» del triaje.

## Relectura de IdleMonitors y Connectivity (2026-12-07)

No encontré ninguna brecha que implementar. Los principios de las filas ya se cumplen en los dos owners:

- La contraseña Wi-Fi viaja por stdin a `cortetsu-connectivity-secret` dentro de una cola serializada. La conexión solo se da por hecha cuando NetworkManager la confirma.
- El inhibidor de sueño se relanza si muere (LID-02) y el sueño espera a que el lock esté confirmado.

Las filas que piden funciones que Cortetsu no tiene quedan como `NUEVA_FUNCION`, porque crearlas es decisión de producto:

- Hotspot (HOT-03, HOT-04).
- IP estática (EXH0042-network-control-01) y DNS por perfil (EXH34-dns-switcher-02).
- Perfiles VPN y su automatización (EXH38-vpn-manager-02/03, OpenVPN 3).
- Mantener la sesión con la tapa cerrada (CAF-01), con riesgo térmico en el portátil cerrado.

LogonBox VPN no está instalado, así que sus filas quedan en `NO_APLICA`. FACE-01 no tiene brecha. Las demás filas asignadas a estos owners por palabras («bloqueo», «red») pertenecen a otros dominios: secretos, OBS, captura o editores.

## Perfil de heap con heaptrack (2026-12-07)

`scripts/verification/heap-profile.py` arranca el shell compuesto desde este checkout dentro del arnés anidado (`launcher_harness.Session`: Hyprland, HOME, D-Bus y runtime propios), con solo `qs` bajo `heaptrack --record-only`. Lo lancé con `ws2_run.py --workspace 3`, con 120 s de reposo. Durante la medición no se tocó ni se señaló el shell de la sesión. Datos en `~/.local/state/cortetsu/heap-profile-20261207/`.

| Medida | Valor |
|---|---|
| Pico de heap (malloc) | 109 MiB |
| Asignaciones | 2,85 M en 125 s (22 800/s; 6 000/s temporales) |
| QImage decodificadas (WebP y SVG, desde Variants de Quickshell) | 42 MiB del pico |
| Sin símbolos (una biblioteca, 330 000 llamadas) | 32 MiB |
| Compilación de QML (QmlIR) | 7 MiB |

Conclusión: malloc explica unos 110 de los 308 MiB del `own_heap_mib` (Pss_Anon + SwapPss). El resto es memoria anónima que heaptrack no intercepta: el heap del motor JS (V4 reserva con mmap), los búferes de Mesa/GL y las pilas de hilos. Los 42 MiB de imágenes son un pico transitorio, no memoria residente (ver «Imágenes» abajo).

Límites de la medición:
- Las bibliotecas Qt no traen símbolos de depuración, así que la atribución llega hasta el decodificador y no hasta la superficie QML.
- La instancia anidada no es la de la sesión: no tiene coordinador (`cortetsu-coordinator` no está en su PATH), ni fondo real, ni la segunda salida.
- Los 75 MiB «leaked» son memoria sin liberar al recibir SIGTERM, no fugas en reposo.

Siguiente paso:
- Medir el heap de V4 con `QV4_MM_STATS=1` en la misma instancia.

### Imágenes: pico transitorio, no residente (2026-12-07)

- `background/Wallpaper.qml` ya fija `sourceSize` al tamaño de pantalla y el lock a la mitad. Los decodificadores PNG y WebP de Qt no reducen al decodificar: decodifican la imagen entera y la escalan después. Medido con heaptrack sobre `qml`: el `wallpaper.webp` 4K con `sourceSize` 1920×1080 tiene un pico de 44 MiB, frente a 36 MiB sin él. El fondo de la sesión (PNG de 4625×2600) cuesta unos 48 MiB transitorios en cada decodificación.
- En reposo, las imágenes vivas ocupan 9,2 MiB, de los que 7,9 MiB son el fondo ya escalado que se muestra. Los dos monitores de 1920×1080 comparten la entrada de la caché.
- Los bloques de más de 32 MiB van por mmap y se devuelven al liberarse, así que el pico no queda en el heap propio. No hay recorte útil: guardar una copia del fondo preescalada evitaría el pico, pero añadiría una caché con escritor propio a cambio de nada residente. No la construyo.
- La mayor partida viva sin atribuir (31,6 MiB, 330 000 llamadas) sale de `libgallium` (Mesa) de la instancia anidada. La sesión real dibuja con NVIDIA, así que esa cifra no es representativa.

### Motor JS (V4) y reparto de la memoria anónima (2026-12-07)

- `heap-profile.py --v4` arranca la instancia aislada sin heaptrack, con `QV4_MM_STATS` y las categorías `qt.qml.gc.*`, y guarda `smaps_rollup`, `smaps` y la prueba de que `--env` llegó a `qs`.
- **V4 no explica la memoria.** En la instancia aislada, el heap gestionado ocupa 11 MiB en chunks, de los que quedan 5,4 MiB vivos tras el GC, más 1 MiB no gestionado. En el `qs` real (lectura de `smaps`, sin señales ni attach), `memfd:JSGCHeap` ocupa 20 MiB de 405 MiB anónimos.
- En el `qs` real, otros 365 MiB son memoria anónima sin nombre, en 98 regiones de 1 a 64 MiB. Unos 110 MiB son malloc (heaptrack). El resto no pasa por malloc: búferes y cachés del driver gráfico (NVIDIA en la sesión, Mesa en la instancia aislada, con cifras parecidas) y las pilas de 57 hilos.
- `MALLOC_ARENA_MAX=2` no sirve. Pss_Anon de la instancia aislada en cuatro muestras: sin la variable, 320 y 322 MiB; con ella, 324 y 323 MiB, con la variable comprobada en el entorno de `qs`. Una primera muestra de 111 MiB, con Rss de 268 MiB frente a unos 482 y el mismo registro, no se repitió en dos intentos y queda como anomalía sin explicar. No se cambia `cortetsu-shell.service`.
- El `qs` real pasó de 308 MiB (línea base de F5) a 405 MiB anónimos en esta sesión. La diferencia es un indicio de crecimiento con el uso, no una medida: hay que comparar en reposo tras `cortetsu shell restart`.

### Huge pages transparentes (THP) inflan la memoria anónima (2026-12-07)

- Corrección de la cifra anterior: en el `qs` real, Pss_Anon es 264 MiB; los 405 MiB sumaban los 128 MiB que están en swap, que Pss_Anon no cuenta. De esos 264 MiB, 138 MiB son huge pages de 2 MiB (`AnonHugePages`); NVIDIA no aporta memoria anónima (sus mapeos `/dev/dri` son compartidos).
- El sistema tiene `transparent_hugepage/enabled = always`: cada región anónima alineada que el proceso toca se respalda con páginas de 2 MiB aunque use una fracción. Las 85 regiones sin nombre de 1 a 64 MiB (malloc grande y cachés del driver) están alineadas a 2 MiB, y por eso parecen enormes.
- Prueba: `heap-profile.py --thp-off` arranca la instancia aislada con `prctl(PR_SET_THP_DISABLE)` heredado por `qs`. Pss_Anon con THP: 334 MiB (244 MiB en huge pages). Sin THP: 165 MiB, con 0 en huge pages; una segunda muestra sin THP dio 18 MiB residentes más 150 MiB en swap (el sistema estaba bajo presión), 168 MiB en total. La mitad de la memoria anónima medida era relleno de huge pages, no datos. La anomalía de 111 MiB de la sección anterior encaja con una muestra tomada antes de que khugepaged consolidara.
- Aplicado (decisión de Dilan, 2026-12-07): `cortetsu-shell.service` lleva `MemoryTHP=disable`, y `cortetsu-launch-persistent` arranca cada app a través de `cortetsu-thp-exec`, que devuelve la política del sistema (`prctl(PR_SET_THP_DISABLE, 0)`) antes de `exec`. Sin ese paso la app heredaría el ajuste por `systemd-run --scope`. `test-launcher-process-scope.py` comprueba el control rojo (0 sin el helper) y el verde (1 con él).
