# Cortetsu 4.0 · F3 triaje de las 31 filas «Revisar»

Base: `main` en `a578a470`. El triaje no implementó ninguna función; los seis incrementos propuestos se implementaron después (lote 9, sección «Estado de los incrementos»). Las decisiones se regeneran en la columna `estado_f3` de la matriz con `estado-fases.py` (diccionario `TRIAJE`), que `check-docs.py --check` vigila.

## Estado real de F3 al empezar

F3 no parte de cero. Antes de este triaje ya había ocho lotes integrados (ver [F0-inventario.md](F0-inventario.md)): TR-01/TR-03 (feedback del launcher), UMB-02, XWAY-01/02, SPWS-03, DND-01, MIC-03, señales a procesos, letras, SYSUNIT-02, MS-02 y la consulta fallida de calendario y archivos. La matriz tenía 19 filas `INTEGRADO`. Este triaje cierra la relectura que el plan pide para las 31 filas «Revisar» y propone los siguientes incrementos.

Límite: el veredicto sale de leer el código de `a578a470` y de ejecutar `test-hypr-actions.py` y `test-hypr-event-policy.py` (ambos PASS). No se probó contra una pérdida real del stream de Hyprland ni se tocó la sesión real.

## 1. Las 31 filas «Revisar» frente a ADR-L1 y al código vigente

ADR-L1: las 31 filas son MIT (30) o CC0 (1), así que la copia sería legal con aviso y registro en `docs/PROVENANCE.md`. Aun así ninguna se adopta copiando: Cortetsu ya tiene su propio adaptador y las ideas se reimplementan. Ninguna fila es GPL-2.0-only ni AGPL.

| Decisión | Filas | IDs |
|---|---:|---|
| Adoptar | 0 | Ninguna es una función nueva que convenga copiar. |
| Adaptar | 2 | UMB-03, HMIN-02 (ambas en el incremento I-1) |
| Rechazar | 11 | SPL-01, HLS-01, SWM-01, SCR-01, HMIN-01, HMIN-03, SWSP-01, NAW-01, NRW-01, EXH0041-niri-workspace-stack-01, EXH0041-niri-workspace-stack-02 |
| Ya cubierto | 18 | UMB-01, UMB-02, HSM-01, XWAY-01, XWAY-02, SPWS-01, SPWS-02, SPWS-03, KBD-01, KBD-02, NAN-01, IIO-01, KIN-01, OVERVIEW-01, OVERVIEW-03, EXH32-taildrop-01, EXH0041-reading-list-05, EXH0041-niri-workspace-stack-03 |

Además se cerraron sin código ARCHAUD-01/02/03 (`SIN_BRECHA`), que `estado_f0` aún daba por `NUEVA_CAPACIDAD` aunque `system-update-rs/src/advisories.rs` ya existe.

| ID | Decisión | Motivo y evidencia |
|---|---|---|
| UMB-01 | Ya cubierto | `CortetsuHypr.qml` es el adaptador único; `services/Hypr.qml:39` solo delega. |
| UMB-02 | Ya cubierto (lote 2) | `CortetsuHyprEventStream.qml` reconecta con backoff y sube la época; `CortetsuHypr.qml:481-493` lo activa con `eventStreamLost` y `resnapshot()` (`:457`). Residual: ver I-6. |
| UMB-03 | Adaptar | `launcher/services/Actions.qml:88` y `BottomHub.qml:480` revalidan la ventana. `SwitcherController.qml:135` y `overview/Content.qml:277` llaman a `focusToplevel(client)` sin revalidar. |
| SPL-01 | Rechazar | Experimento sin demanda. Reiniciar divisiones de dwindle sería un segundo escritor del layout sellado; solo existe `layoutmsg togglesplit` en `config/hypr-user.lua:223`. |
| HSM-01 | Ya cubierto | El único submap es el de captura de teclados, con su UI (`keyboards/CaptureFlow.js:14`). |
| HLS-01 | Rechazar | Un único layout sellado; cambiarlo en vivo sería un segundo escritor. |
| SWM-01 | Rechazar | Sway fuera de alcance. Equivalente en Hyprland: HSM-01. |
| SCR-01 | Rechazar | El layout scrolling no se usa. |
| XWAY-01 | Ya cubierto (lote 3) | `CortetsuToplevels.js:75-79`, `CortetsuWindowInfoPopup.qml:81`, `tst_CortetsuToplevels.qml:92-96`. |
| XWAY-02 | Ya cubierto (lotes 2 y 4) | `snapshotEpoch` y `snapshotAt` (`CortetsuHypr.qml:190-191`, `:457-472`); `CortetsuShellInspect.js:219-223`. |
| SPWS-01 | Ya cubierto | `overview/WindowCard.qml:283` distingue `special:`. |
| SPWS-02 | Ya cubierto | `CortetsuHyprActions.js:3-31` (`luaString`) y `:47-53`; `test-hypr-actions.py` PASS. |
| SPWS-03 | Ya cubierto (lotes 2 y 4) | `monitorEventAt` (`CortetsuHypr.qml:192`, `:430-440`) y `HyprEventPolicy.monitorOf` (`CortetsuHyprEventPolicy.js:53-64`). |
| KBD-01 | Ya cubierto | LED y estado conocido en `CortetsuHypr.qml:45-164`. |
| KBD-02 | Ya cubierto | Un FileView por LED (`:136-137`) y `test-cortetsu-keyboard-state-runtime.py`. |
| HMIN-01 | Rechazar | Hyprland no minimiza y Cortetsu no tiene owner de minimizado. |
| HMIN-02 | Adaptar | `moveWindow` es atómico (`CortetsuHyprActions.js:144-158`: `follow` va dentro de la misma orden), así que no hay «mover y luego enfocar». Pero `focusToplevel` (`CortetsuHypr.qml:384-393`) descarta el `bool` de `focusWorkspace` y envía `focusWindow` igualmente. |
| HMIN-03 | Rechazar | Depende de HMIN-01. |
| SWSP-01 | Rechazar | Scratchpad de Sway; el equivalente (special workspaces) existe. |
| NAW-01 | Rechazar | Niri fuera de alcance. |
| NAN-01 | Ya cubierto | `CortetsuConfig.qml:227` (`reducedMotion`) con owner único. |
| IIO-01 | Ya cubierto | `hardware-runtime-rs/src/display.rs:313-333` valida `transform`; `DisplayTransaction` aplica con vista previa y reversión. No hay sensor IIO. |
| NRW-01 | Rechazar | Niri; el Hub no pide modo de puntos. |
| KIN-01 | Ya cubierto | `clientsProbeDelay` (`CortetsuHypr.qml:272-281`) fusiona ráfagas; contadores en inspect. |
| OVERVIEW-01 | Ya cubierto | `modules/overview` es el mapa por monitor. |
| OVERVIEW-03 | Ya cubierto | `cortetsu/tests/test-overview-keys.node.js`. |
| EXH32-taildrop-01 | Ya cubierto | Portal FileChooser propio (`config/portal/cortetsu.portal`, `docs/FILE_CHOOSER.md`). El envío por Tailscale es API externa y queda tras autorización. |
| EXH0041-reading-list-05 | Ya cubierto | Mismo portal. La descarga remota (SSRF, DNS rebinding) queda tras autorización de API. |
| EXH0041-niri-workspace-stack-01 | Rechazar | Niri; el Overview ya dibuja workspaces por monitor. |
| EXH0041-niri-workspace-stack-02 | Rechazar | Streams Niri/Umbriel; la reconexión propia es UMB-02. |
| EXH0041-niri-workspace-stack-03 | Ya cubierto | `moveWindow` y `focusWorkspace` con id explícito; la revalidación al enfocar sigue en I-1. |

## 2. Las 29 filas que citan `CortetsuHypr.qml`

Son las 31 menos las dos del portal. Resultado frente al adaptador actual (`CortetsuHypr.qml` 494 líneas, `CortetsuHyprEventStream.qml`, `CortetsuHyprEventPolicy.js`, `CortetsuHyprActions.js`; Tejido incluido):

| Estado | Filas |
|---|---:|
| Ya resuelta (cambió desde el plan: lote 2, 3 o 4) | 4: UMB-02, XWAY-01, XWAY-02, SPWS-03 |
| Sigue vigente en parte | 2: UMB-03, HMIN-02 |
| Sin brecha en el código actual | 12: UMB-01, HSM-01, SPWS-01, SPWS-02, KBD-01, KBD-02, NAN-01, IIO-01, KIN-01, OVERVIEW-01, OVERVIEW-03, niri-workspace-stack-03 |
| No aplica (compositor, función ausente o sin demanda) | 11: SPL-01, HLS-01, SWM-01, SCR-01, HMIN-01, HMIN-03, SWSP-01, NAW-01, NRW-01, niri-workspace-stack-01, niri-workspace-stack-02 |

**UMB-02 (época y resnapshot).** Resuelta con un límite que sigue abierto. Lo que hay: al activarse `eventStreamLost`, `CortetsuHyprEventStream` lee `.socket2` por su cuenta, reconecta con backoff (1 ms, luego 250 ms a 30 s), sube `epoch` en cada conexión y emite `resynced`, que llama a `resnapshot()` (monitores, workspaces, toplevels, clients y teclado, con `snapshotEpoch` y marca por monitor). Lo que no hay: la pérdida solo se detecta tras un `focusWorkspace` propio (`expectWorkspaceEvent`, `:196`), así que un shell inactivo cuyo stream cae sigue obsoleto hasta la primera acción. Propuesto como I-6.

**HMIN-02 (no enfocar tras acción fallida).** Cambió respecto a la lectura de F0 (`SIN_BRECHA`). El caso literal (mover y luego enfocar) no existe porque `movetoworkspace` es atómico. Pero `focusToplevel` sí encadena dos órdenes: `focusWorkspace` y `focusWindow`, y ignora que la primera devuelva `false` (nombre de workspace especial no válido en el parser legacy) o que la ventana ya no exista. `Hyprland.dispatch` no devuelve resultado, así que `true` solo significa «enviado». Propuesto como I-1.

## 3. Incrementos propuestos

Ninguno es P0. Las 16 filas P0 pendientes son funciones nuevas con API externa (Claude, OAuth, Wallhaven, YouTube Music…), hardware ausente, o sin owner (`EXH0043-global-menu-03`, `EXH0043-ufw-03`, `EXH0043-localsend-plus-01/02`), y requieren decisión de producto o autorización de Dilan. Los seis incrementos son P1 y salen de la relectura contra el código, igual que los lotes 5 a 8. Orden de ejecución sugerido: I-1, I-4, I-6, I-2, I-3, I-5.

| ID | ID fuente | Qué cambia | Prueba funcional | Criterio de aceptación | Riesgo | Tamaño | Reversión |
|---|---|---|---|---|---|---|---|
| I-1 | UMB-03, HMIN-02, EXH0041-unified-taskbar-03, EXH0041-herdr-03, EXH32-lunar-workspaces-03 | Una función pura `focusPlan(live, client, focusedWsId)` en `CortetsuToplevels.js` decide los pasos. `focusToplevel` no hace nada si la ventana ya no está en `liveAddresses` y no envía `focusWindow` si `focusWorkspace` devolvió `false`. | `tst_CortetsuToplevels.qml`: ventana cerrada, workspace especial, mismo workspace (se omite), nombre inválido, lista desconocida (`null` deja pasar). | Cerrar una ventana entre elegirla en Alt+Tab o Overview y confirmar no cambia de workspace ni enfoca nada. Con lista desconocida el comportamiento actual no cambia. | Bajo. Falso rechazo si `liveAddresses` va retrasada: hay una consulta de 40 ms tras `openwindow`. | S | `git revert` del commit; sin estado ni migración. |
| I-2 | TR-01 (principio de feedback), sin fila propia | `Apps.launch` devuelve `bool`; si no hay comando o `launchPersistent` falla, muestra «No se pudo abrir X» y no llama a `remember(entry)`. Hoy solo hace `console.warn` (`Apps.qml:151-153`) y cierra el launcher. | Prueba QML con fixture (patrón `LauncherFilesFixture.qml`): entrada sin comando devuelve `false`, emite aviso y no entra en recientes. | Una entrada rota no se anota como reciente y el usuario ve el motivo. Límite declarado: `systemd-run --scope` vive lo que la app, así que un fallo posterior de la app no se detecta. | Bajo. | S | `git revert`. |
| I-3 | EXH36-keyboard-02 | `KbLayoutModel.switchTo` compara el índice leído de `hyprctl devices` tras `switchxkblayout` con el pedido; si difiere o el comando sale distinto de 0, avisa en vez de dejar el rótulo anterior sin explicación. | Prueba de runtime con `hyprctl` falso en el `PATH` (patrón `test-cortetsu-keyboard-state-runtime.py`): éxito, índice que no cambia, salida distinta de 0, JSON ilegible (estado desconocido). | Un cambio que Hyprland no aplicó se anuncia; uno aplicado no muestra aviso. | Bajo. Falso aviso si otro cliente cambia el grupo a la vez. | S | `git revert`. |
| I-4 | SYSUNIT-03 (principio de recibo con relectura) | `power.rs` `set-enabled` comprueba, tras `enable --now` o `disable --now`, que `is-active` coincide (`active` o `activating` al activar; no `active` al desactivar). Si no, restaura `enabled`, devuelve `ok=false` y un error explícito. Hoy devuelve éxito con solo el código de salida de `systemctl` (`power.rs:359-364`). | Prueba Rust con el `systemctl` falso de `cortetsu/hardware-runtime-rs/tests/common/mod.rs`: sale 0 pero `is-active` dice `inactive` (debe fallar y restaurar la configuración); éxito real; consulta sin respuesta (desconocido, no «detenido»). | La página de automatización nunca muestra «activo» sin que `is-active` lo confirme. | Medio-bajo. Unidad que arranca lento: aceptar `activating`. | S | `git revert`; `config.json` conserva su formato. |
| I-5 | EXH0041-unified-taskbar-03 (acciones verificadas) | `SwitcherController.moveSelected` pinta el badge del workspace de forma optimista (`:190-193`). Tras la acción lo reconcilia con el workspace real de la ventana y lo corrige si Hyprland rechazó el movimiento. | Extender `tst_SwitcherLogic.qml` con `Logic.reconcileWorkspace(entries, live)`: movimiento aceptado, rechazado, ventana cerrada en medio. | El badge nunca muestra un workspace que Hyprland no aplicó. | Medio: toca el conmutador, ruta caliente. Mantener el cálculo en `SwitcherLogic.js`. | M | `git revert`. |
| I-6 | UMB-02 (residual), XWAY-02 | Además de tras `focusWorkspace`, lanzar una vez la comprobación del stream (`expectWorkspaceEvent`) al abrir el Overview o el conmutador, para que un stream caído sin acciones propias se detecte. | `HyprEventStreamFixture.qml` o `test-cortetsu-hypr-adapters.py` con `hyprctl activeworkspace` falso que devuelve otro id y sin eventos: `eventStreamLost` pasa a `true` y se emite `resnapshot`. Control rojo: con un evento dentro de la ventana no se declara pérdida. | Un stream perdido se recupera en la siguiente apertura de una superficie, sin sondeo en reposo. Un cambio de workspace legítimo durante la ventana de 1,5 s no dispara falsa pérdida. | Medio-bajo. Un `hyprctl` extra por apertura, fuera de la ruta de pintado (1,5 s después). Medir el p95 de apertura frente al presupuesto de +16 ms. | S | `git revert`. |

Queda fuera de esta lista, a propósito:

- Las filas que piden una función que Cortetsu no tiene (hotspot, IP estática, VPN, estante de archivos): son decisión de producto y ya están marcadas `NUEVA_FUNCION` o `NUEVA_CAPACIDAD`.
- KCB-02 (batería Keychron): Cortetsu solo lee la batería del portátil; `CortetsuPower.qml:12-18` ya separa `ready`, `available` y presencia.
- Protección del escritor de configuración: `CortetsuConfig.qml:1344-1381` ya tiene `recovery`, `saveError` y escritura propia. Sin brecha demostrada.

## Estado de los incrementos (lote 9)

Un commit por incremento, en el orden I-1, I-4, I-6, I-2, I-3, I-5. Cada incremento lleva su prueba; no todas fallan sin el arreglo. Comprobado quitando el arreglo: fallan I-1 (llama a `focusPlan`, que no existía), I-3 (sin la guarda, la prueba registra clics que llegan a `hyprctl`), I-5 (exige que `reconcileTimer` no exista) e I-6 (sin `checkEventStream` no se arma la comprobación). I-4 e I-2 pasan por la prueba de contrato nueva, pero no se midió que fallen sin el cambio; la prueba de I-1 sobre el nombre rechazado fija el contrato del plan y no ejercita `focusToplevel`.

| ID | Estado | Evidencia |
|---|---|---|
| I-1 | Hecho | `focusPlan` en `CortetsuToplevels.js`; `focusToplevel` no actúa sobre una ventana cerrada ni enfoca tras un `focusWorkspace` no enviado. `tst_CortetsuToplevels.qml` (6 pruebas nuevas). Un `false` de `focusWorkspace` solo ocurre con un nombre que el parser rechaza; la prueba fija que el plan conserva ese nombre y `focusToplevel` se detiene. |
| I-4 | Hecho | `power.rs` `confirm_active`; `contracts.rs`: `enabling_the_automation_needs_is_active_to_agree` y `disabling_the_automation_needs_the_unit_to_stop` fallan sin el cambio. Consulta sin respuesta: `ok=true` con `service.known=false` (la página ya muestra «desconocido»); no se revierte nada porque `systemctl` sí aceptó la orden. Una sola definición de «activo» (`is_up`: `active` o `activating`) para `status` y `set-enabled`; el fake de `systemctl` sale con 3 en `activating`, como el real, y la prueba lee `service.active` tal como lo verá la página. Límite: si la unidad no concuerda con lo pedido, o `systemctl` falla, solo se restaura `config.enabled` al valor previo y se devuelve el error; la unidad no se devuelve a su estado anterior, queda como `systemctl` la dejó. |
| I-6 | Hecho | `checkEventStream()` en `CortetsuHypr.qml`, llamado desde `OverviewController.open` y `SwitcherController.openSwitcher`. `test-cortetsu-hypr-stream-check-runtime.py` con `hyprctl` falso: una sola consulta con dos aperturas, ninguna si llega un evento dentro de la ventana, ninguna con el stream ya perdido. La prueba ya no precalienta con `expectWorkspaceEvent`: verifica que la apertura arma la comprobación y que una segunda no la rearma. Sin medición de coste (no afirmaba nada); la consulta sale 1,5 s después. La prueba sigue copiando 14 archivos: apuntar al árbol real carga todo el shell (`module qs.services is not installed`). |
| I-2 | Hecho | `Apps.launch` devuelve `bool`; `LauncherAppsFixture.qml` (registrado en `scripts/cortetsu test`). El camino de éxito no se ejecuta en la prueba para no lanzar procesos. |
| I-3 | Hecho | `KbLayoutModel.classify` (pura) y `switchTo`, que ignora clics mientras haya un cambio pendiente o una lectura abierta, y lee siempre después del cambio. `KbLayoutSwitchFixture.qml` se ejecuta desde `test-cortetsu-kblayout-switch-runtime.py` (no desde `scripts/cortetsu test`): aplicado, índice sin cambio, salida distinta de 0, JSON ilegible, y los clics intermedios no llegan a `hyprctl`. |
| I-5 | Hecho | `reconcileWorkspace` en `SwitcherLogic.js`; el conmutador reconcilia al cambiar el modelo de ventanas o al llegar un evento, sin temporizador; 4 pruebas en `tst_SwitcherLogic.qml`. Límite: un movimiento que Hyprland rechaza no cambia nada ni emite evento, así que su rótulo se corrige en el siguiente evento, no al instante. |

## Reversión del triaje

`git revert` del commit deja la matriz como estaba: el cambio son 31 celdas de `estado_f3` y el diccionario `TRIAJE` de `estado-fases.py`. `python3 docs/roadmap/4.0-borrador/estado-fases.py --check` y `python3 scripts/verification/check-docs.py --check` deben pasar.
