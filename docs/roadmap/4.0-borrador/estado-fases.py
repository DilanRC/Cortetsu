#!/usr/bin/env python3
"""Añade o actualiza las columnas `estado_f0`, `estado_f3`, `estado_f4` y `veredicto_4_0` de la matriz r1.

Idempotente: vuelve a calcular ambas columnas desde las tablas de este archivo
y conserva intactas las 26 columnas de r1. Con --check no escribe: falla si
la matriz no coincide con lo regenerado o si un owner citado no existe.
"""
import csv, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from triage_reglas import OWNERS, classify, classify_f4  # noqa: E402

REPO = Path(__file__).resolve().parents[3]

MATRIX = Path(__file__).with_name('Cortetsu-4.0-matriz-Noctalia-r1.csv')

# Relectura F0 contra HEAD 63cbc102 de las 31 filas «Revisar» y las 20
# YA_EXISTE→ADAPTAR (48 únicas). Evidencia en F0-inventario.md.
F0 = {
 'UMB-01': 'SIN_BRECHA: CortetsuHypr.qml es el adaptador único sobre Quickshell.Hyprland',
 'UMB-02': 'BRECHA: el stream perdido se detecta (eventStreamLost) pero exige reiniciar el shell; Quickshell no reconecta',
 'UMB-03': 'SIN_BRECHA: BottomHub y Actions revalidan la dirección contra Hyprland.toplevels antes de enfocar',
 'SPL-01': 'EXPERIMENTO: sin cambio de evidencia',
 'HSM-01': 'SIN_BRECHA: el único submap es el de captura de teclados, que ya tiene su propia UI (CaptureFlow.js)',
 'HLS-01': 'NO_APLICA: un único layout (dwindle, general.lua sellado); cambiarlo en vivo sería un segundo escritor de configuración',
 'SWM-01': 'SOLO_IDEA: Sway fuera de alcance; equivalente Hyprland = HSM-01',
 'SCR-01': 'NO_APLICA: el layout scrolling no se usa',
 'XWAY-01': 'BRECHA: la ficha de ventana no mostraba el protocolo',
 'XWAY-02': 'BRECHA: snapshot sin época propia del compositor (ligado a UMB-02)',
 'SPWS-01': 'SIN_BRECHA: Overview y WindowCard ya distinguen special:',
 'SPWS-02': 'SIN_BRECHA: CortetsuHyprActions.js escapa con luaString/legacyWorkspaceNameSafe',
 'SPWS-03': 'BRECHA: sin freshness por monitor (ligado a UMB-02)',
 'KBD-01': 'SIN_BRECHA: LED Bloq Mayús/Num en CortetsuHypr + CortetsuLockStatusPopup',
 'KBD-02': 'SIN_BRECHA: un FileView por LED y test-cortetsu-keyboard-state-runtime.py',
 'HMIN-01': 'NO_APLICA: Hyprland 0.57 no minimiza y Cortetsu no tiene owner de minimizado',
 'HMIN-02': 'SIN_BRECHA: no hay mover-y-luego-enfocar; movetoworkspace es atómico y el foco revalida la dirección',
 'HMIN-03': 'NO_APLICA: depende de HMIN-01',
 'SWSP-01': 'SOLO_IDEA: scratchpad Sway; equivalente special workspaces existe',
 'NAW-01': 'SOLO_IDEA: Niri fuera de alcance',
 'NAN-01': 'SIN_BRECHA: reducedMotion/motionScale en CortetsuConfig con owner único',
 'IIO-01': 'SIN_BRECHA: rotación manual en DisplayPage (transform 0..7 validado) con preview y watchdog; el equipo no tiene sensor IIO',
 'NRW-01': 'SOLO_IDEA: Niri; modo puntos del Hub pendiente de valor',
 'KIN-01': 'SIN_BRECHA: clientsProbeDelay coalesce ráfagas; contadores en inspect',
 'OVERVIEW-01': 'SIN_BRECHA: modules/overview implementa el mapa por monitor',
 'OVERVIEW-03': 'SIN_BRECHA: test-overview-keys.node.js cubre el teclado',
 'EXH32-taildrop-01': 'YA_EXISTE: portal FileChooser propio (config/portal/cortetsu.portal)',
 'EXH0041-reading-list-05': 'YA_EXISTE: portal FileChooser propio (config/portal/cortetsu.portal)',
 'EXH0041-niri-workspace-stack-01': 'SOLO_IDEA: Niri; equivalente Overview existe',
 'EXH0041-niri-workspace-stack-02': 'DESCARTAR: sin cambio',
 'EXH0041-niri-workspace-stack-03': 'SIN_BRECHA: moveWindow/focusWorkspace con id explícito',
 'KAO-01': 'SIN_BRECHA: EmojiSearch.js + Emojis.qml',
 'TR-04': 'SIN_BRECHA: Files.qml descarta respuestas de una consulta abandonada (startedFor)',
 'TIM-01': 'SIN_BRECHA: desktop-runtime-rs/pomodoro.rs es el owner único',
 'WCL-01': 'SIN_BRECHA: useTwelveHourClock en ClockUnitsSection',
 'WPS-01': 'SIN_BRECHA: acción «Fondo aleatorio» en Actions.qml',
 'CUS-01': 'SIN_BRECHA: Actions.qml configurable; argumentos libres fuera de política',
 'BCL-01': 'SIN_BRECHA: formato y fecha en ClockUnitsSection',
 'AGY-01': 'DESCARTAR_POLITICA: lanzar un CLI en un directorio configurable es shell/argumentos libres',
 'MED-01': 'SIN_BRECHA: idleInhibitWhenAudio en IdleMonitors/PowerSection',
 'BATW-01': 'SIN_BRECHA: CortetsuPower expone ready y estado desconocido',
 'SYSMON-01': 'SIN_BRECHA: tarjetas available/unavailableText en hardware',
 'PMAN-01': 'SIN_BRECHA: columna Usuario y búsqueda por usuario en ProcessesPage',
 'KAN-01': 'SIN_BRECHA: DisplayTransaction con preview y reversión',
 'AFN-01': 'SIN_BRECHA: SensorsPage muestra ventiladores sin asusctl',
 'PP-01': 'SIN_BRECHA: transacción compare-and-restore en hardware-runtime-rs/gamemode.rs',
 'NWD-01': 'SIN_BRECHA: DisplayTransaction con preview por monitor',
 'EXH29-pomodoro-01': 'SIN_BRECHA: owner pomodoro.rs',
}
# Relectura de las 128 filas P0/P1 cuyo owner existe en Cortetsu.
OWNED = {
 'PMAN-02': 'SIN_BRECHA: sendSignal revalida pid:start_ticks contra la última lectura',
 'SYSMON-02': 'SIN_BRECHA: hardware.rs indexa los ticks por pid:start',
 'SYSUP-01': 'SIN_BRECHA: un solo helper de consulta; la actualización corre en terminal',
 'SYSUP-02': 'SIN_BRECHA: sin streaming por stdout; el resultado es el código de salida',
 'SYSUP-06': 'SIN_BRECHA: checkedAt solo se fija con éxito y se muestra la hora',
 'AU2-01': 'SIN_BRECHA: error por fuente (repoError/aurError)',
 'AU2-02': 'SIN_BRECHA: la terminal muestra el código real de la actualización',
 'GMODE-03': 'SIN_BRECHA: restore deja RECOVERY_REQUIRED y conserva el snapshot si falla',
 'GMODE-05': 'SIN_BRECHA: compare-and-restore solo revierte valores que siguen en el objetivo',
 'PP-02': 'SIN_BRECHA: compare-and-restore de gamemode.rs',
 'MIR-02': 'SIN_BRECHA: DisplayTransaction con watchdog de restauración',
 'REG-01': 'SIN_BRECHA: recorder.rs valida la región con regex anclada y coordenadas con signo; cancelar no amplía a pantalla',
 'SCR-05': 'SIN_BRECHA: selección cancelada aborta sin fallback a pantalla completa',
 'BPM-02': 'SIN_BRECHA: CortetsuPower usa UPower con ready/estado desconocido',
 'KUMA-02': 'SIN_BRECHA: Gpu.qml cuenta consumidores activos',
 'GMODE-04': 'SIN_BRECHA: Gpu.qml cuenta consumidores activos',
 'EXH0043-lyrics-01': 'SIN_BRECHA: Lyrics.qml consume el owner único Players',
 'EXH0043-lyrics-carousel-01': 'SIN_BRECHA: Lyrics y Players ya son el servicio único',
 'EXH0043-media-lyrics-01': 'SIN_BRECHA: Lyrics prueba carpeta local antes que red y admite --offline',
 'EXH0043-media-lyrics-03': 'SIN_BRECHA: owner único de MPRIS',
 'EXH0043-lyrics-carousel-05': 'SIN_BRECHA: backend configurable con modo solo local (--offline)',
 'EXH0042-world-radio-02': 'SIN_BRECHA: DashMediaPlayer usa Players (MPRIS)',
 'EXH0042-sonolith-01': 'SIN_BRECHA: DashMediaPlayer usa Players (MPRIS)',
 'EXH0040-network-toolkit-01': 'SIN_BRECHA: Connectivity.qml es el owner de NetworkManager',
 'EXH0040-processes-01': 'SIN_BRECHA: ProcessesPage congela la lista (togglePause) y el detalle tiene su propio intervalo (detailIntervalMs)',
 'HOT-03': 'NUEVA_FUNCION: Cortetsu no crea hotspots (decisión de producto). El principio ya rige en Wi-Fi: la contraseña va por stdin a cortetsu-connectivity-secret, nunca en argv (ConnectivityNmAdapter save-secret)',
 'HOT-04': 'NUEVA_FUNCION: sin hotspot. El principio ya rige: ConnectivityWifi da por conectada la red solo tras observar el estado de NetworkManager (operation id)',
 'EXH0042-network-control-01': 'NUEVA_FUNCION: Cortetsu no edita IP estática/DHCP; crear la transacción con ventana de confirmación es decisión de producto',
 'EXH34-dns-switcher-02': 'NUEVA_FUNCION: sin cambio de DNS por perfil; decisión de producto',
 'EXH38-vpn-manager-02': 'NUEVA_FUNCION: Cortetsu solo conmuta proveedores VPN ya configurados (CortetsuConfig.vpn); automatizar por red es decisión de producto',
 'EXH38-vpn-manager-03': 'NUEVA_FUNCION: sin importación ni edición de perfiles VPN; decisión de producto',
 'EXH0040-openvpn3-01': 'NUEVA_FUNCION: sin adaptador OpenVPN 3 (no instalado en el equipo)',
 'EXH0040-openvpn3-02': 'NUEVA_FUNCION: depende de EXH0040-openvpn3-01',
 'EXH0040-openvpn3-03': 'NUEVA_FUNCION: depende de EXH0040-openvpn3-01',
 'EXH0042-logonbox-01': 'NO_APLICA: LogonBox VPN no está instalado',
 'EXH0042-logonbox-02': 'NO_APLICA: LogonBox VPN no está instalado',
 'EXH0042-logonbox-03': 'NO_APLICA: LogonBox VPN no está instalado',
 'CAF-01': 'NUEVA_FUNCION: mantener la sesión con la tapa cerrada no existe; el inhibidor de sueño (LID-02) solo retrasa para bloquear. Riesgo térmico en portátil cerrado: decisión de Dilan',
 'FACE-01': 'SIN_BRECHA: IdleMonitors y el lock son owners distintos y el sueño espera la confirmación del lock; sin cámara en el alcance',
 'DND-01': 'BRECHA: no había evento de compartir pantalla en el coordinador (cerrada en F3 lote 4)',
 'MIC-03': 'BRECHA: setAudioSource asignaba preferredDefaultAudioSource sin readback (cerrada en F3 lote 4)',
}
F3 = {
 'TR-01': 'INTEGRADO lote1: estados ayuda/carga/error/resultado verificados; LauncherFilesFixture.qml',
 'TR-03': 'INTEGRADO lote1: limpia resultados de la consulta anterior al buscar; LauncherFilesFixture.qml',
 'XWAY-01': 'INTEGRADO lote3: protocolo Wayland/XWayland/desconocido y tamaño desconocido en la ficha; tst_CortetsuToplevels',
 'PMAN-03': 'INTEGRADO lote3: el estado refleja el resultado real de kill (enviado/sin permiso/terminado/fallo); tst_ProcessSignal',
 'SYSUP-03': 'INTEGRADO lote3: un fallo de yay ya no equivale a «sin actualizaciones»; test-system-updates.sh',
 'SYSUP-04': 'INTEGRADO lote3: respuesta con forma inválida = error, nunca lista vacía',
 'SHL-01': 'INTEGRADO lote3: Flatpak como tercera fuente con error propio y acción «Solo Flatpak»; test-system-updates.sh',
 'LID-02': 'INTEGRADO lote3: el inhibidor de suspensión se relanza si muere mientras se necesita',
 'UMB-02': 'INTEGRADO lotes 2 y 9: CortetsuHyprEventStream.qml reconecta .socket2 con backoff, época y resnapshot; HyprEventStreamFixture.qml; el lote 9 (I-6) comprueba una vez el stream al abrir Overview o el conmutador, sin sondeo en reposo; test-cortetsu-hypr-stream-check-runtime.py',
 'XWAY-02': 'INTEGRADO lotes 2 y 4: época del stream propio (fallback_epoch) y época por resnapshot (snapshot_epoch, snapshot_age_ms en inspect)',
 'SPWS-03': 'INTEGRADO lotes 2 y 4: refresco tras la pérdida y freshness por monitor por eventos de foco, alta y movimiento de workspace, y por resnapshot, que poda monitores retirados (monitor_event_age_ms en inspect; HyprEventPolicy.monitorOf)',
 'DND-01': 'INTEGRADO lote4: el observador acepta screencast>>ESTADO (solo el bit); cuenta de compartires que se olvida al perder el stream; regla consentida screencast-dnd-on y fullscreen-dnd-off no apaga DND mientras se comparte; TestDefaultDndFollowsScreenSharing',
 'MIC-03': 'INTEGRADO lote4: el cambio de salida o entrada se confirma leyendo el predeterminado de PipeWire; si no se confirma en 3 s, un aviso lo dice (AudioPolicy.switchConfirmed)',
 'UMB-03': 'INTEGRADO lote9 (I-1): focusPlan (CortetsuToplevels.js) revalida la ventana contra liveAddresses y focusToplevel no enfoca una ventana cerrada; tst_CortetsuToplevels',
 'HMIN-02': 'INTEGRADO lote9 (I-1): focusToplevel no envía focusWindow si focusWorkspace no se envió (nombre no válido); tst_CortetsuToplevels (focusPlan) y lógica en CortetsuHypr.qml',
 'EXH0041-unified-taskbar-03': 'INTEGRADO lote9 (I-1 e I-5): el foco no actúa sobre una ventana cerrada y la insignia de workspace del conmutador se concilia con el workspace real (reconcileWorkspace); tst_CortetsuToplevels y tst_SwitcherLogic',
 'EXH0041-herdr-03': 'INTEGRADO lote9 (I-1): el foco de una ventana ya cerrada no cambia de workspace; tst_CortetsuToplevels',
 'EXH32-lunar-workspaces-03': 'INTEGRADO lote9 (I-1): el foco de una ventana ya cerrada no cambia de workspace; tst_CortetsuToplevels',
 'SYSUNIT-03': 'INTEGRADO lote9 (I-4): set-enabled relee is-active tras enable/disable --now (activating cuenta como arrancado), restaura enabled y devuelve ok=false si no cuadra; una consulta sin respuesta sigue siendo desconocida; tests de contracts.rs',
 'EXH36-keyboard-02': 'INTEGRADO lote9 (I-3): KbLayoutModel.switchTo comprueba el código de salida y el índice releído de hyprctl devices y avisa si Hyprland no aplicó el cambio o no se pudo comprobar; test-cortetsu-kblayout-switch-runtime.py',
 'EXH0040-processes-02': 'INTEGRADO lote5: --signal PID:START:SEÑAL del probe relee start_ticks en /proc justo antes de kill(2) y responde sent/denied/gone/replaced; SIGKILL sigue con confirmación armada; signal_tests y tst_ProcessSignal',
 'EXH32-procmon-02': 'INTEGRADO lote5: --signal PID:START:SEÑAL del probe relee start_ticks en /proc justo antes de kill(2) y responde sent/denied/gone/replaced; SIGKILL sigue con confirmación armada; signal_tests y tst_ProcessSignal',
 'CONT-process-monitor-02': 'INTEGRADO lote5: --signal PID:START:SEÑAL del probe relee start_ticks en /proc justo antes de kill(2) y responde sent/denied/gone/replaced; SIGKILL sigue con confirmación armada; signal_tests y tst_ProcessSignal',
 'EXH0043-lyrics-carousel-06': 'INTEGRADO lote6: caché de letras acotada (12) en LyricsCache.js; un fallo de búsqueda se reintenta tras 5 min en vez de quedar como «sin letra»; una canción que llega con otra búsqueda en curso se busca al terminar; tst_LyricsCache',
 'SYSUNIT-02': 'INTEGRADO lote7: power.rs distingue una consulta a systemctl sin respuesta (unknown) de un servicio detenido, y la página de automatización lo dice; service_state_tests y tst_ServiceState',
 'MS-02': 'INTEGRADO lote7: el historial del portapapeles solo anuncia «Copiado» para una imagen cuando wl-copy la aceptó; con el archivo ausente lo dice y el panel sigue abierto; test-cortetsu-clipboard-copy-runtime.py',
 'OCR-02': 'SIN_BRECHA: utilities.rs solo notifica tras confirmar wl-copy; un fallo de copia no se anuncia como copiado',
 'EXH0043-umbriel-settings-02': 'SIN_BRECHA: DisplayArrangement.qml dibuja las salidas a escala y permite arrastrarlas antes de aplicar',
 'EXH38-umbriel-monitor-control-03': 'SIN_BRECHA: DisplayTransaction aplica con vista previa, temporizador de confirmación y reversión automática'
}

# F3 · triaje de las 31 filas «Revisar» (F3-triaje.md): decisión Adoptar / Adaptar /
# Rechazar / Ya cubierto con su evidencia. Las cuatro ya INTEGRADAS más arriba
# (UMB-02, XWAY-01, XWAY-02, SPWS-03) cuentan como Ya cubierto.
TRIAJE = {
 'UMB-01': 'YA_CUBIERTO: CortetsuHypr.qml es el único adaptador; services/Hypr.qml solo delega (Hypr.qml:39)',
 'UMB-03': 'ADAPTAR: el launcher (Actions.qml:88) y BottomHub (:480) revalidan, pero focusToplevel (Switcher y Overview) no; incremento I-1',
 'SPL-01': 'RECHAZAR: experimento sin demanda; reiniciar divisiones sería un segundo escritor del layout sellado',
 'HSM-01': 'YA_CUBIERTO: el único submap es el de captura de teclados, con su UI (CaptureFlow.js:14)',
 'HLS-01': 'RECHAZAR: un solo layout sellado en config; cambiarlo en vivo sería un segundo escritor',
 'SWM-01': 'RECHAZAR: Sway fuera de alcance; solo idea, equivalente HSM-01',
 'SCR-01': 'RECHAZAR: el layout scrolling no se usa',
 'SPWS-01': 'YA_CUBIERTO: WindowCard.qml:283 distingue special: en el Overview',
 'SPWS-02': 'YA_CUBIERTO: CortetsuHyprActions.js luaString y legacyWorkspaceNameSafe; test-hypr-actions.py',
 'KBD-01': 'YA_CUBIERTO: LED en CortetsuHypr.qml:136-164 y CortetsuLockStatusPopup',
 'KBD-02': 'YA_CUBIERTO: un FileView por LED y test-cortetsu-keyboard-state-runtime.py',
 'HMIN-01': 'RECHAZAR: Hyprland no minimiza y no hay owner de minimizado',
 'HMIN-02': 'ADAPTAR: los movimientos son atómicos, pero focusToplevel ignora el fallo de focusWorkspace y enfoca igual; incremento I-1',
 'HMIN-03': 'RECHAZAR: depende de HMIN-01',
 'SWSP-01': 'RECHAZAR: scratchpad de Sway; el equivalente (special workspaces) ya existe',
 'NAW-01': 'RECHAZAR: Niri fuera de alcance; solo idea',
 'NAN-01': 'YA_CUBIERTO: CortetsuConfig.qml:227 reducedMotion con owner único',
 'IIO-01': 'YA_CUBIERTO: display.rs:313-333 valida transform y DisplayTransaction aplica con vista previa y reversión',
 'NRW-01': 'RECHAZAR: Niri; el Hub no necesita un modo de puntos',
 'KIN-01': 'YA_CUBIERTO: clientsProbeDelay (CortetsuHypr.qml:272) fusiona ráfagas; contadores en inspect',
 'OVERVIEW-01': 'YA_CUBIERTO: modules/overview es el mapa por monitor',
 'OVERVIEW-03': 'YA_CUBIERTO: cortetsu/tests/test-overview-keys.node.js cubre el teclado',
 'EXH32-taildrop-01': 'YA_CUBIERTO: el selector por portal propio existe (config/portal/cortetsu.portal); el envío por Tailscale queda tras autorización de API',
 'EXH0041-reading-list-05': 'YA_CUBIERTO: el selector por portal propio existe (config/portal/cortetsu.portal); la descarga remota queda tras autorización de API',
 'EXH0041-niri-workspace-stack-01': 'RECHAZAR: Niri; el Overview ya dibuja workspaces por monitor',
 'EXH0041-niri-workspace-stack-02': 'RECHAZAR: streams Niri/Umbriel; la reconexión propia es UMB-02',
 'EXH0041-niri-workspace-stack-03': 'YA_CUBIERTO: moveWindow y focusWorkspace con id explícito (CortetsuHyprActions.js:144); la revalidación al enfocar sigue en I-1',
 'ARCHAUD-01': 'SIN_BRECHA: avisos del Arch Security Tracker en system-update-rs/src/advisories.rs y UpdatesAdvisories.qml',
 'ARCHAUD-02': 'SIN_BRECHA: error, vacío legítimo y caché obsoleta se distinguen (advisories.rs:162-190, UpdatesAdvisories.qml:70-120)',
 'ARCHAUD-03': 'SIN_BRECHA: la fecha de la consulta y «sin conexión: datos guardados» se muestran; no existe filtro que oculte avisos',
}

# F4 · relectura individual de las 20 filas P0/P1 contra `main` en 7ffbcd86
# (F4-triaje.md, sección 2). Veredictos: VIABLE, YA_CUBIERTA, RECHAZAR, FISICA.
# Ninguna fila P0/P1 resultó VIABLE ni FISICA: los incrementos salen de las
# P2/P3 y de los criterios de la fase (F4-triaje.md, sección 4).
F4 = {
 'EXH33-kwallet-secrets-01': 'RECHAZAR: el equipo usa gnome-keyring y cortetsu-prompter ya responde sus diálogos (docs/SECRET-PROMPTS.md); no hay kwalletd6 que integrar',
 'EXH36-sony_headphones-02': 'RECHAZAR: protocolo RFCOMM de ingeniería inversa y sin auriculares Sony en el equipo; ConnectivityBluetooth.qml no tiene owner de ANC',
 'EXH0040-opencodex-bar-01': 'RECHAZAR: cuotas de cuentas por servicio remoto con token; exige autorización de API de Dilan y un owner de cuotas inexistente',
 'EXH0040-gocryptfs-01': 'RECHAZAR: montajes cifrados con passfile y fusermount; sin owner de filesystem ni secretos en Cortetsu y gocryptfs no está en uso',
 'EXH0041-wireview-pro-ii-02': 'RECHAZAR: escribe ventilador y fallos de una tarjeta que el equipo no tiene; HardwareTelemetry.qml es solo lectura',
 'EXH0041-herdr-04': 'RECHAZAR: herdr no está instalado y matar o borrar sesiones externas no tiene owner ni contrato en Cortetsu',
 'EXH0041-motionpaper-05': 'YA_CUBIERTA: Orbital pausa con batería, pantalla completa, bloqueo y contexto (orbital_session.rs pause_reason; SteamPlayback.qml) y fija fps; solo falta medir vatios con batería (incremento I-5)',
 'EXH0042-claudecode-02': 'RECHAZAR: agrega transcripciones privadas con curl y credenciales; sin owner y fuera de un escritorio',
 'EXH0042-soundcore-buds-01': 'RECHAZAR: depende de openscq30 y de un modelo concreto de auriculares ausente; sin owner de ANC',
 'EXH0042-cutemonitor-ups-04': 'RECHAZAR: el HP Victus no tiene UPS; autoprueba y mute alteran un dispositivo físico ausente',
 'EXH0042-shipyard-03': 'RECHAZAR: lanzar contenedores exige el socket de docker, equivalente a privilegio root; docker no se usa',
 'EXH0042-claude-operator-02': 'RECHAZAR: cuota del proveedor con credencial bearer; requiere autorización explícita de API',
 'EXH0042-headroom-01': 'RECHAZAR: endpoints no documentados con OAuth y CLI de terceros; requiere autorización de API',
 'EXH0043-ruh-vpn-03': 'RECHAZAR: kill switch con nft y pkexec puede cortar la red del portátil; VPN.qml solo conmuta proveedores ya configurados',
 'EXH0043-global-menu-01': 'RECHAZAR: Hyprland no expone menú global ni hay consumidor en la barra; el puente D-Bus sería un spike sin superficie',
 'EXH0043-nectarlink-02': 'RECHAZAR: acciones de teléfono sin segundo factor ni dispositivo; el equipo no usa NectarLink',
 'EXH0043-localsend-plus-03': 'RECHAZAR: descubrimiento multicast de LocalSend, que no está instalado; sin owner de transferencia',
 'EXH0043-binance-02': 'RECHAZAR: cuenta de exchange con claves en Secret Service; requiere autorización de API y política de solo lectura',
 'EXH0043-keymap-03': 'YA_CUBIERTA: cortetsu-keybinds escribe de forma atómica, valida con luac, recarga y relee hyprctl binds -j o restaura el snapshot (docs/KEYBINDS.md)',
 'EXH0043-wallpaper-station-05': 'RECHAZAR: Orbital es el único owner de fondos animados (orbital_session.rs, backend único) y ya limita fps, escala y pausa a pantalla completa; awww sería un segundo motor',
}
# F4 · filas P2/P3 leídas a mano porque las reglas de `classify_f4` las dejan
# en CANDIDATA_F4 o las clasifican mal (mango/tablet por palabras clave).
F4_MANUAL = {
 'SPL-01': 'RECHAZAR: ya rechazada en F3 (ver estado_f3); reiniciar divisiones sería un segundo escritor del layout sellado',
 'LID-01': 'INTEGRADO I-4 (FISICA pendiente): Ajustes › Energía muestra de solo lectura HandleLidSwitch, ExternalPower, Docked, LidClosed y los inhibidores leídos de logind (desconocido si no se leyó); con la tapa cerrada y otra salida activa se apaga la interna y vuelve al abrir (cortetsu-display-transaction lid); test-lid-status-runtime, test-lid-monitor-runtime, test-display-lid-nested',
 'EXH38-mango-displays-03': 'INTEGRADO I-3 (FISICA pendiente): Modo de proyección ofrece Duplicar origen en destino con mirror de Hyprland en el plan de display.rs, con vista previa y reversión; test-display-mirror-nested, test-settings-display-layout',
 'EXH39-tablet-display-01': 'INTEGRADO I-3 (FISICA pendiente): la parte de espejo por salida se cubre con I-3; la extensión a una tableta exige un backend remoto que no existe y se rechaza',
 'CONT-mpvpaper-01': 'YA_CUBIERTA: Orbital ya elige calidad por monitor (Orbital.qualityFor) y pausa con batería o pantalla completa',
 'EXH0040-gslapper-02': 'RECHAZAR: el trait Backend de orbital_session.rs lista un único motor (almamu-wayland); detectar flags de otro motor no tiene consumidor',
 'EXH0041-beszel-desktop-03': 'ADAPTAR en I-2: solo el principio de histéresis y cooldown, aplicado a la batería crítica; Beszel (servidor remoto) queda tras autorización de API',
 'EXH0043-pixel-shift-02': 'NO_APLICA: el panel del portátil es LCD; el riesgo de quemado OLED no existe',
 'EXH0041-als-brightness-02': 'NO_APLICA: el equipo no tiene sensor de luz ambiental',
}

def short(row_id):
    return row_id.split('::', 1)[1]

def main():
    rows = list(csv.DictReader(MATRIX.open(newline='', encoding='utf-8')))
    extra = ('estado_f0', 'estado_f3', 'estado_f4', 'veredicto_4_0')
    fields = [f for f in rows[0].keys() if f not in extra] + list(extra)
    missing = [o for _, o in OWNERS if not (REPO / o).exists()]
    if missing:
        sys.exit(f'Owners inexistentes: {missing}')
    for r in rows:
        sid = short(r['id'])
        f0 = F0.get(sid) or OWNED.get(sid)
        if f0 is None and sid in F3:
            f0 = 'BRECHA: cerrada en F3 (ver estado_f3)'
        if f0 is None:
            if r['fase_candidata'].startswith('F4'):
                f0 = 'EXCLUIDA_F4'
            elif r['clase_4_0'].startswith('P0/P1'):
                f0 = ('NUEVA_CAPACIDAD: Cortetsu no tiene el owner ni la función; construirla es una '
                      'decisión de producto de Dilan. El principio queda registrado para cuando se adopte')
            elif r['clase_4_0'].startswith('Descarte'):
                f0 = 'DESCARTADA: la clase 4.0 ya la descarta; sin trabajo'
            elif r['clase_4_0'].startswith('P2/P3'):
                # F5: optional improvements are adopted by their owner after
                # the dependencies close; none is built without that choice.
                f0 = ('OPCIONAL_F5: mejora opcional; la adopción la decide Dilan como owner. '
                      'Si se adopta, rige politica_licencia y requiere prueba por capacidad')
            else:
                f0 = 'PENDIENTE: fuera de la relectura F0'
        r['estado_f0'] = f0
        r['estado_f3'] = F3.get(sid) or TRIAJE.get(sid, '')
        r['estado_f4'] = ''
        if r['fase_candidata'] == 'F4':
            if sid in F4 or sid in F4_MANUAL:
                r['estado_f4'] = F4.get(sid) or F4_MANUAL[sid]
            else:
                dom, ver, regla = classify_f4(r)
                r['estado_f4'] = f'{dom} · {ver}: {regla}'
        pending = f0.startswith(('NUEVA_CAPACIDAD', 'OPCIONAL_F5'))
        r['veredicto_4_0'] = classify(r) if pending else ''
    unknown = (set(F0) | set(OWNED) | set(F3) | set(TRIAJE) | set(F4) | set(F4_MANUAL)) - {short(r['id']) for r in rows}
    if unknown:
        sys.exit(f'IDs desconocidos: {sorted(unknown)}')
    import io
    buf = io.StringIO()
    w = csv.DictWriter(buf, fieldnames=fields, lineterminator='\n')
    w.writeheader(); w.writerows(rows)
    if '--check' in sys.argv:
        if MATRIX.read_text(encoding='utf-8') != buf.getvalue():
            sys.exit('La matriz no está al día: ejecuta estado-fases.py')
        return
    MATRIX.write_text(buf.getvalue(), encoding='utf-8')

if __name__ == '__main__':
    main()
