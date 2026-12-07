# Cortetsu 4.0 · F0 inventario y brechas

Base: `main` en `63cbc102`, rama `claude/cortetsu-4-0-0a8947`. Alcance decidido por Dilan: F0, F1, F2, F3 y F5. **F4 (escalado mixto y energía) queda excluida**; sus 156 filas se marcan `EXCLUIDA_F4` salvo la relectura de `SPL-01`.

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

Banco nuevo, de solo lectura: `scripts/verification/idle-baseline.py` (CPU por `usage_usec` del cgroup de `cortetsu-shell.service`, cambios de contexto por segundo de todas las tareas como aproximación de wakeups, PSS del `qs` principal y procesos lanzados). No envía teclas, señales ni IPC.

Sesión real del 2026-12-07, HP Victus, sin superficies abiertas a propósito, n = 5 ventanas de 60 s:

| Métrica | Mediana | p95 | Mín–máx |
|---|---:|---:|---|
| CPU del shell (ms/min) | 409 | 1.066 | 219–1.066 |
| Wakeups/s (cambios de contexto) | 147 | 373 | 103–373 |
| PSS de `qs` (MiB) | 557 | 560 | 499–560 |
| Procesos lanzados por ventana | 0 | 1 | 0–1 |

La corrida **no es concluyente**. Durante la medición hubo compilaciones y pruebas en paralelo, y la sesión seguía en uso. La dispersión de CPU (×5) y de wakeups (×3,6) supera cualquier umbral relativo. El PSS es estable dentro de la corrida (±2 %), pero queda muy por encima de los 232 MiB de la revisión 2.1. Ese salto de PSS es una incidencia abierta y no un umbral: requiere medir tras `cortetsu shell restart` antes de compararlo. La latencia de apertura no se volvió a medir, porque abrir superficies en la sesión real roba el teclado. Siguen como referencia las cifras del 2026-12-04 en `docs/PERFORMANCE.md` (OSD 17,5–20 ms y bloqueo 83 ms hasta el primer fotograma, medianas de 10).

## Umbrales

Se mantienen los umbrales provisionales del plan r1. Ninguno se confirma ni se sustituye mientras no exista una corrida en reposo controlado. Las condiciones son: sin cargas en paralelo, tras un reinicio del shell, con 5 minutos de asentamiento y n ≥ 5. Para wakeups y CPU se añade una regla: si el p95 supera el doble de la mediana, la corrida se repite antes de comparar. Repetir con `scripts/verification/idle-baseline.py -n 5 --seconds 60`.

## Qué queda

- F1 cerrada: las cinco condiciones de salida tienen prueba.
- F2 cerrada como motor y contrato con fixtures. Ningún owner mutable tiene hoy un formato schema 2; la adopción se hará por formato cuando lo necesite. Conectarlo a las generaciones selladas de `SYSTEM.json` crearía un segundo escritor. Las migraciones ad hoc de `cortetsu/platform-rs/src/migrations.rs` (Caelestia → Cortetsu) no tienen discriminador de schema; se retiran cuando ningún equipo conserve configuración Caelestia, no se portan al motor.
- F3: lote 1 integrado (TR-01/TR-03). Lote 2 integrado: UMB-02. Cuando Cortetsu detecta que perdió el stream de eventos de Quickshell, abre su propio lector de `.socket2` (`cortetsu/modules/CortetsuHyprEventStream.qml`). Ese lector reconecta con backoff y sube la época en cada conexión. Después rehace la instantánea completa (monitores, workspaces, ventanas, teclado) por el socket de peticiones. `cortetsu-shell inspect` lo expone como `fallback_connected` y `fallback_epoch`. XWAY-02 y SPWS-03 quedan parciales. Restan 473 filas P0/P1 y las brechas HSM-01, HLS-01, SCR-01, HMIN-02 e IIO-01.
- Límite de UMB-02: la detección de pérdida sigue dependiendo de un dispatch de workspace propio (sin sondeo en reposo). El lector se probó contra un servidor falso, no contra una pérdida real del stream de Hyprland.
- F5: sin empezar.
