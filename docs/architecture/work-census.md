# Censo de trabajo repetido

Generado por `scripts/verification/work-census.py`; no lo edites a mano. Los procesos
del shell están en Hardware → Procesos → Inicio y en `startup-components.json`.

El dueño es el archivo. «Mientras» es a la vez lo que lo activa y lo que lo para.

El motivo se escribe en ese script. Un temporizador nuevo sin motivo hace fallar la prueba.

## Con una vista abierta (26)

| Archivo | Motivo | Cada | Mientras |
| --- | --- | --- | --- |
| `modules/alarm/AlarmCard.qml` | Minutos que faltan para la alarma | 60000 ms | `card.visible` |
| `modules/bar/popouts/CortetsuMediaPopup.qml` | Posición de lo que suena | 1000 ms | `root.visible && Players.playing && root.length > 0` |
| `modules/center/sections/CalendarSection.qml` | Cambio de día y de hora | 60000 ms | `root.visible` |
| `modules/center/sections/GitHubRun.qml` | Ejecución de CI que se está mirando y no ha terminado | 15000 ms | `root.visible && !!root.run && root.said.tone === "busy"` |
| `modules/center/sections/VercelDeployment.qml` | Despliegue que se está mirando y no ha terminado | 10000 ms | `root.visible && !!root.item && root.said.tone === "busy"` |
| `modules/dashboard/DashMediaPlayer.qml` | Posición de lo que suena | 1000 ms | `!!player.active && player.active.isPlaying && player.dashboardOpen` |
| `modules/dashboard/Today.qml` | Hora de los próximos eventos | 60000 ms | `root.screenState?.dashboard ?? false` |
| `modules/desktop/widgets/AgendaWidget.qml` | Sincronizar la agenda del widget a la vista | `15 * 60000` | `agenda.syncing` |
| `modules/hardware/EnergyPage.qml` | Consumo y batería | 2000 ms | `root.visible` |
| `modules/hardware/HardwareHealthProbe.qml` | Salud de discos y servicios | `root.intervalMs` | `root.active` |
| `modules/hardware/HardwareTelemetry.qml` | Lectura compartida del Centro de Hardware | `root.intervalMs` | `root.active` |
| `modules/hardware/PortsProbe.qml` | Puertos en escucha | `root.intervalMs` | `root.active` |
| `modules/hardware/PowerAutomationPage.qml` | Estado del servicio de energía | 3500 ms | `root.visible` |
| `modules/hardware/PowerPage.qml` | Perfil y límites de energía | 2500 ms | `root.visible` |
| `modules/hardware/ShellDiagnosis.qml` | Diagnóstico de Cortetsu, solo abierto | 5000 ms | `root.sampling` |
| `modules/lock/LockClock.qml` | Movimiento ambiental del bloqueo; para con las pantallas apagadas o movimiento reducido | 50 ms | Sesión bloqueada, tarjeta a la vista y movimiento permitido (LockCard) |
| `modules/lock/LockMusicCard.qml` | Posición de lo que suena | 1000 ms | `root.visible && !!root.player?.isPlaying` |
| `modules/osd/FullContent.qml` | Posición de lo que suena | 1000 ms | `!!root.player && root.player.isPlaying && (root.screenState?.osd ?? false)` |
| `modules/wallpaper/WorkshopBrowser.qml` | Descargas del Workshop que se siguen | 2500 ms | `root.visible && Object.keys(root.watched).length > 0` |
| `services/Cpu.qml` | Temperatura del procesador | 10000 ms | `root.consumers > 0` |
| `services/Cpu.qml` | Carga del procesador | 2000 ms | `root.consumers > 0` |
| `services/Gpu.qml` | Lectura de las tarjetas; no despierta una suspendida | 3000 ms | `root.consumers > 0` |
| `services/Lyrics.qml` | Línea de la letra que toca | 200 ms | `root.consumers > 0 && root.synced && !!root.player?.isPlaying` |
| `services/Memory.qml` | Memoria usada | 2000 ms | `root.consumers > 0` |
| `services/NetworkUsage.qml` | Tráfico por interfaz | 2000 ms | `root.consumers > 0` |
| `services/Storage.qml` | Espacio del disco | 15000 ms | `root.consumers > 0` |

## Por una tarea pedida (8)

| Archivo | Motivo | Cada | Mientras |
| --- | --- | --- | --- |
| `modules/CortetsuPolicyBridge.qml` | Releer una acción pedida hasta verla aplicada | 500 ms | `root.pendingAction?.phase === "readback"` |
| `modules/CortetsuRecorder.qml` | Duración de la grabación en marcha | 1000 ms | `root.running` |
| `modules/keyboards/KeyboardsBackend.qml` | Esperar la respuesta de la prueba de teclado | 500 ms | Desde «Probar teclas» hasta terminar la prueba o cerrar la vista |
| `modules/session/Content.qml` | Cuenta atrás de la acción de sesión elegida | 1000 ms | Desde elegir la acción hasta confirmarla, cancelarla, cerrar el menú o vencer el plazo |
| `modules/wallpaper/WallpaperRotation.qml` | Rotación de fondos, si está encendida | `root.tickMs` | `root.enabled && root.loaded` |
| `services/ConnectivityBluetooth.qml` | Releer BlueZ hasta confirmar el cambio pedido | 500 ms | Hasta que BlueZ lo confirma, falla o vence el plazo de la operación |
| `services/DisplayTransaction.qml` | Cuenta atrás de la vista previa de pantalla | 500 ms | `root.active` |
| `services/SystemUpgrade.qml` | Progreso de la actualización del sistema en marcha | 1000 ms | `root.status?.state === "running" \|\| root.startState === "starting"` |

## Reintento acotado (2)

| Archivo | Motivo | Cada | Mientras |
| --- | --- | --- | --- |
| `modules/CortetsuPolicyBridge.qml` | Conectar con el coordinador; para al conseguirlo | 5000 ms | `root.started && !root.stopping && root.descriptor === null && root.sessionAvailable` |
| `modules/CortetsuRetryTimer.qml` | Espera creciente de los avisos; para al conseguirlo o al agotar intentos | `1000 * Math.pow(2, Math.min(root.attempts, root.maxDoublings))` | Lo decide quien lo usa: mientras su archivo no esté listo |

## De fondo (6)

| Archivo | Motivo | Cada | Mientras |
| --- | --- | --- | --- |
| `modules/CortetsuPolicyBridge.qml` | Confirmar cada 20 s que el coordinador de automatización sigue vivo | 20000 ms | `root.usable` |
| `services/Notifs.qml` | Texto «hace 5 min» de los avisos guardados; un solo reloj para todos | 30000 ms | `root.list.length > 0` |
| `services/Orbital.qml` | Latido del supervisor de fondos: si el shell muere, el supervisor lo sabe | 5000 ms | `root.available` |
| `services/integrations/GitHubNotifications.qml` | Avisos de GitHub, solo con la integración encendida | 300000 ms | `true` |
| `services/integrations/VercelDeployments.qml` | Despliegues de Vercel, solo con la integración encendida | 600000 ms | `true` |
| `services/integrations/WeatherFeed.qml` | Clima, solo con la integración encendida | `CortetsuConfig.weatherRefreshInterval` | `true` |
