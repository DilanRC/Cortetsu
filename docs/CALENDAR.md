# Calendar, Google Calendar y Focus/Pomodoro

Cortetsu integra calendario mensual de solo lectura, agenda diaria y Pomodoro persistente. OAuth y HTTP viven en `cortetsu/bin/cortetsu-calendar`; QML consume JSON estructurado y ejecuta acciones explícitas del helper.

## Google Calendar: solo lectura

Scopes:

```text
https://www.googleapis.com/auth/calendar.events.readonly
https://www.googleapis.com/auth/calendar.calendarlist.readonly
```

No existe ruta de escritura de eventos, calendarios, recordatorios ni invitaciones.

## OAuth

1. Habilitar Google Calendar API.
2. Crear credenciales OAuth **Desktop application**.
3. Guardar el JSON en `~/.config/cortetsu/calendar-client.json` con modo `0600`.
4. Abrir Calendar o ejecutar `cortetsu-calendar sync --force`.

El flujo usa PKCE, `state` aleatorio, callback sólo en `127.0.0.1` y timeout global de cinco minutos. El refresh token vive en Secret Service bajo `cortetsu-google-calendar`; nunca se escribe en cache, configuración o logs. La migración v2 mueve de forma silenciosa el secreto anterior sólo cuando es necesario y lo elimina después de confirmar la nueva entrada.

## Sincronización

Se solicita al abrir desde Bottom Hub, shortcut o IPC. Un cache menor de 15 minutos se reutiliza; el refresco manual fuerza consulta nueva. Se conservan 62 días anteriores y 370 futuros, paginación, recurrencias expandidas, zona horaria IANA y eventos de varios días.

```text
$XDG_CONFIG_HOME/cortetsu/calendar-selection.json
$XDG_CACHE_HOME/cortetsu/calendar-events.json
```

## Teclado

- Flechas: día anterior/siguiente y semana anterior/siguiente; cruzan de mes y de año.
- RePág/AvPág: mes anterior/siguiente en el mismo día, o el último del mes si no existe (31 de enero → 28 o 29 de febrero).
- Inicio: hoy.
- Tab llega a los chips de calendario; Espacio o Intro los activan o desactivan (rol `CheckBox` para lectores de pantalla).
- Esc cierra, como en toda superficie retenida.

Hoy se marca con un anillo neutro y el día elegido con relleno, para que no se confundan. Las fechas usan la
configuración regional («Domingo, 11 de octubre»). Prueba: `scripts/features/test-cortetsu-calendar-keyboard-runtime.py`.

## Arquitectura en el shell

| Pieza | Responsabilidad |
|---|---|
| `modules/calendar/CalendarService.qml` (singleton) | caché de eventos, selección de calendarios y el único proceso de sincronización; pide una sincronización cuando el Calendario se abre en cualquier pantalla |
| `modules/calendar/CalendarModel.js` | reglas de fecha puras: rejilla del mes (lunes primero), eventos por día en una pasada, fin exclusivo de los eventos de día completo, movimientos de teclado (`dayForKey`, `addMonths`) |
| `modules/calendar/Content.qml`, `PomodoroCard.qml` | presentación; `SystemClock` por minutos solo con el panel abierto para que «hoy» cambie a medianoche |
| `modules/pomodoro/Pomodoro.qml` (singleton) | estado leído del archivo del helper, órdenes, el daemon y el aviso de fin de fase |
| `modules/pomodoro/PomodoroModel.js` | lo que se muestra: tiempo restante (`h:mm:ss` desde una hora), progreso, botón principal y si un aviso es nuevo |
| `modules/pomodoro/TimerEntry.qml` | campo del temporizador libre en la tarjeta del Calendario: Intro inicia, el mismo botón cancela, el error del helper se muestra bajo el campo |
| `modules/dashboard/Today.qml`, `Focus.qml` | tarjetas del Dashboard sobre los mismos servicios |

Hay una instancia de cada servicio por shell. Antes, cada vista (dos por pantalla, contando una copia oculta en
la ventana de cajones) tenía su propia caché, su proceso de sincronización y su copia de la máquina de estados de
Pomodoro, y releía los archivos con `text()` tras `fileChanged` sin `reload()`, así que no veía los cambios.

## Focus/Pomodoro

```text
$XDG_STATE_HOME/cortetsu/pomodoro.json                 estado (schema 2; `timerTotalMs` es opcional)
$XDG_STATE_HOME/cortetsu/pomodoro-notification.json    último aviso de fin de fase
```

Ciclo predeterminado:

```text
25 min FOCUS -> 5 min BREAK
cada 4 sesiones -> 15 min LONG_BREAK
BREAK/LONG_BREAK -> FOCUS
```

Contrato de `cortetsu-pomodoro`:

- `status|start|pause|resume|skip|reset|cancel|timer <duración>` imprimen el estado en JSON; solo escriben el archivo si cambia.
- El helper es el único que calcula transiciones. Una fase termina en un instante de reloj de pared
  (`targetEndTimestamp`, segundos UTC), así que el tiempo sobrevive a reinicios del shell y a la suspensión, y un
  cambio de zona horaria no lo mueve. La fase siguiente empieza cuando se detecta el final (tras suspender, al
  despertar).
- Si el reloj retrocede, a una fase nunca le queda más que su duración completa. Si avanza, la fase termina antes:
  con reloj de pared no hay forma de distinguirlo de una suspensión.
- Cada fin de fase pasa por `settle()`, con el lock del estado: quien lo detecta primero (daemon u orden) guarda la
  fase nueva y escribe un único aviso. Antes solo el daemon avisaba y una orden en el instante del final lo perdía.
- `reset` reinicia el ciclo y conserva `focusMinutes`, `shortBreakMinutes`, `longBreakMinutes` y
  `sessionsBeforeLongBreak` (antes los borraba).
- Un estado en fase activa sin `targetEndTimestamp` se recupera como `IDLE`.
- `daemon`: un solo daemon por usuario (lock). Duerme sobre `CLOCK_BOOTTIME` en tramos de hasta 30 s hacia el
  final de la fase y sin despertar en reposo; las órdenes lo despiertan con `SIGUSR1`. `CLOCK_BOOTTIME` cuenta el
  tiempo suspendido, así que una fase que vence en `s2idle` se cierra al reanudar (con el reloj monótono anterior
  tardaba lo que quedara del tramo, hasta 30 s). Al despertar, si `~/.local/bin/cortetsu-pomodoro` apunta a otra
  generación de helpers, se reejecuta en ella con el mismo PID; `cortetsu install` lo despierta con
  `cortetsu-pomodoro wake`. Antes
  leía el archivo cada 0,5 s para siempre (en una sesión real: 118 827 despertares y 58 s de CPU en 16,5 h).
- Escrituras atómicas con `fsync`, modo `0600`.

### Temporizador libre

`cortetsu-pomodoro timer <duración>` inicia una cuenta atrás única sobre el mismo motor: fase `TIMER`, sin
descansos ni sesiones, con `timerTotalMs` en el estado (campo opcional: un estado anterior se lee igual con 0). Pausar,
reanudar (`pause`, `resume`) y cancelar (`cancel`, que conserva ajustes y sesiones; `reset` también lo borra) usan
las mismas órdenes. Al terminar vuelve a `IDLE` y escribe el aviso «Temporizador terminado» por el canal de los
demás. Iniciar un temporizador sustituye a otro temporizador (en marcha o en pausa); con un pomodoro en curso o en pausa se
rechaza («Hay un pomodoro en curso; deténlo antes», código 2). `skip` no lo afecta.

Formatos de duración (sin distinguir mayúsculas; mínimo 1 s, máximo 24 h):

| Forma | Ejemplos |
|---|---|
| Unidades `h`, `m`, `s` en ese orden, una vez cada una | `5m`, `1h30m`, `90s`, `1h 5m 10s`, `90m` |
| Reloj `m:ss` o `h:mm:ss` | `1:30` = 1 min 30 s, `90:00`, `1:05:00` |
| Solo dígitos, alineados a la derecha como `HHMMSS` | `130` = 1:30, `5` = 5 s, `10000` = 1 h |

No se admiten espacios dentro de un número (`1 5m`). En las formas con dígitos o reloj, minutos y segundos deben ser menores que 60: `90` se rechaza (usa `90s`). Una
entrada inválida sale por stderr con un mensaje en español y código 2, sin tocar el estado; la tarjeta lo muestra
bajo el campo. El parser es `parse_timer` en `desktop-runtime-rs/src/pomodoro.rs`, el único que valida.

La tarjeta del Calendario trae el campo; el panel de Foco del Dashboard muestra el temporizador y «Cancelar». No hay
prefijo `>timer` en el launcher: un modo nuevo exige un proveedor, una fila de Ajustes y su orden guardado, y el
campo del Calendario y la orden `cortetsu-pomodoro timer 5m` (una acción de usuario del launcher) ya lo cubren.

El shell muestra un aviso por cada fin de fase escrito después de arrancar; uno anterior no se repite al recargar.

## Pruebas

```bash
cortetsu-calendar disconnect
bash cortetsu/tests/test-calendar-readonly.sh
python3 cortetsu/tests/test-calendar-credentials.py
python3 cortetsu/tests/test-calendar-polish.py
python3 cortetsu/tests/test-pomodoro.py                          # helper y daemon, reloj simulado, estado privado
python3 cortetsu/tests/test-calendar-pomodoro-services.py        # servicios reales en Quickshell, HOME privado
QT_QPA_PLATFORM=offscreen qmltestrunner -input cortetsu/tests/qml/calendar
QT_QPA_PLATFORM=offscreen qmltestrunner -input cortetsu/tests/qml/pomodoro
```
