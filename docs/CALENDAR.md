# Calendar, Google Calendar, Focus/Pomodoro y alarmas

Cortetsu integra calendario mensual de solo lectura, agenda diaria, Pomodoro persistente y alarmas a una hora local. OAuth y HTTP viven en `cortetsu/bin/cortetsu-calendar`; QML consume JSON estructurado y ejecuta acciones explícitas del helper.

## Google Calendar: solo lectura

Scopes:

```text
https://www.googleapis.com/auth/calendar.events.readonly
https://www.googleapis.com/auth/calendar.calendarlist.readonly
```

Con Google Tasks activada se añade `tasks.readonly`.

No existe ruta de escritura de eventos, calendarios, recordatorios ni invitaciones.

Con el interruptor de Google Calendar apagado (Ajustes › Apps y servicios › Integraciones) la agenda no sincroniza ni lee la sesión ni el caché; el mes, el Pomodoro y las alarmas siguen igual.

## OAuth

1. Habilitar Google Calendar API.
2. Crear credenciales OAuth **Desktop application**.
3. Guardar el JSON en `~/.config/cortetsu/calendar-client.json` con modo `0600`.
4. Activar Google Calendar en Ajustes y abrir Calendar, o ejecutar `cortetsu-calendar sync --force`.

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
| `modules/alarm/Alarm.qml` (singleton) | estado leído de `alarms.json`, órdenes y el daemon de alarmas (`cortetsu:alarm`) |
| `modules/alarm/AlarmModel.js`, `AlarmCard.qml`, `AlarmField.qml` | lo que se muestra (días, «Hoy/Mañana», hora de la próxima) y la tarjeta con su formulario |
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

## Alarmas

Alarmas a una hora local, con repetición por días de la semana y posponer. Motor, CLI y daemon:
`cortetsu-alarm` (`desktop-runtime-rs/src/alarm/` (`core`, `notifier`, `daemon`), el mismo binario multicall que `cortetsu-pomodoro`).

```text
$XDG_STATE_HOME/cortetsu/alarms.json         estado (schema 1), modo 0600
$XDG_STATE_HOME/cortetsu/alarm-state.lock    lock del estado
$XDG_STATE_HOME/cortetsu/alarm-daemon.lock   daemon único (contiene su PID)
$XDG_STATE_HOME/cortetsu/alarms.json.corrupt-<hora> archivo que no es JSON, apartado (nunca se pisa uno anterior)
```

### CLI

Cada orden imprime el estado en JSON (`add` añade `"added": ID`). Un error de validación sale por stderr en
español con código 2 y no toca el estado.

| Orden | Efecto |
|---|---|
| `add HH:MM [--days lun,mar,...\|--once] [--label texto]` | alta. Sin `--days` ni `--once`: todos los días. `--once`: suena una vez y se apaga |
| `list` | estado (también liquida lo vencido) |
| `remove ID` | borra |
| `enable ID` / `disable ID` | activa (desde ahora: una hora ya pasada hoy no suena tarde) / apaga y cancela un posponer |
| `snooze [min]` | pospone lo que suena `min` minutos (1 a 120, por defecto 9). Sin nada sonando es un error |
| `dismiss` | para lo que suena y olvida las perdidas. Siempre acaba bien: el botón de la notificación y la orden pueden coincidir |
| `daemon`, `wake` | internos: el shell arranca el daemon, `cortetsu install` lo despierta |

La hora es `HH:MM` o `H:MM` (00:00 a 23:59). Días: `lun,mar,mie,jue,vie,sab,dom` (también con nombre completo y
acentos), o `diario`, `laborables`, `finde`; un día repetido se rechaza. Etiqueta: hasta 60 caracteres, sin
caracteres de control. Máximo 32 alarmas. Los ID no se reutilizan.

### Cómo se decide cuándo suena

- Una alarma es una **hora de pared local**. La próxima vez se calcula desde `armedAt` (el último alta, activación,
  disparo o posponer) con la zona vigente, y se recalcula en cada lectura: un cambio de zona horaria o de reglas de
  horario de verano mueve la alarma, no deja un instante UTC viejo.
- **Horario de verano.** Una hora que no existe (02:15, 02:30 o 02:45 el día que 02:00 salta a 03:00) suena en el
  primer minuto que sí existe, el final real del salto (03:00), también si el salto es de 30 minutos. Una hora que ocurre dos veces suena en su **primera** ocurrencia, una vez.
- **Suspensión o equipo apagado.** El daemon duerme sobre `CLOCK_BOOTTIME` en tramos de hasta 30 s, así que al
  despertar de `s2idle` se revisa casi al instante. Una alarma que venció hace **10 minutos o menos** suena al
  despertar; con más retraso **no suena**: pasa a `missed` y se avisa como «Alarma perdida» (sin botones). Una
  repetitiva queda armada para su próxima vez; una de una sola vez se apaga. Tras una parada larga suena la
  **última** ocurrencia que cae en la gracia y las anteriores cuentan como una sola entrada perdida (un diario de las
  07:00 con el equipo apagado del día 0 a las 22:00 al día 2 a las 07:05: suena la del día 2 y se pierde la del
  día 1), no una por día.
- Si el reloj retrocede, `armedAt` se recorta al ahora: una alarma nunca se retrasa por una corrección de reloj. Un
  posponer a más de 2 h en el futuro (reloj corregido hacia atrás) se descarta.
- Lo que suena y nadie contesta deja de contar como sonando a la hora (`ringing` caduca); `snooze` y `dismiss` lo
  contestan antes.
- Un posponer de una alarma de una sola vez funciona aunque ya esté apagada; su siguiente vencimiento es el posponer.
- Un archivo que no es JSON se aparta a `alarms.json.corrupt-<hora>` (con sufijo si ya existe) y se sigue con una
  lista vacía (son datos del usuario). Un error de lectura distinto (permisos, E/S) **aborta** sin escribir nada: la
  orden falla con «no se pudo leer», y el daemon lo registra y reintenta a los 30 s. Un archivo de forma antigua o
  parcial se lee tolerante (alarma a alarma, `nextId` y `armedAt` por defecto) y se reescribe completo una vez.
- Una alarma cuyo `days` no se puede leer (falta, no es una lista o trae un valor fuera de 1 a 7) no se adivina como
  «una vez» ni «diaria»: se conserva apagada con `damaged: true`, la tarjeta dice «Días dañados», no se puede activar
  (error, código 2) y sí borrar.

### Aviso y botones

Cualquier proceso (daemon u orden) liquida lo vencido y lo deja en `ringing` del estado; **solo el daemon** habla
con el servidor de notificaciones. Envía `org.freedesktop.Notifications.Notify` con urgencia crítica (la tarjeta del
centro de notificaciones queda en pantalla con sus acciones) y las acciones `Posponer 9 min` y `Descartar`; la
alarma perdida va sin acciones y con urgencia normal. Pulsar un botón aplica `snooze` o `dismiss` con el lock del
estado. Si se contesta por la tarjeta del Calendario o por la CLI, el daemon cierra la tarjeta de notificación.

- Un aviso se marca `notified` solo cuando el servidor lo aceptó; un reinicio del daemon no lo repite. Si falla
  (sin servidor, bus caído) se reintenta con espera creciente (2, 4, 8 … 60 s) mientras la entrada siga vigente
  (una hora) y la conexión se reconstruye tras un error; entre tanto la alarma queda en `ringing` y se ve en la
  tarjeta del Calendario.
- Las tarjetas se siguen por alarma: si una deja de sonar (contestada, desactivada o eliminada) su tarjeta se
  cierra aunque otra siga sonando. Cerrar una tarjeta con un clic en el cuerpo solo la cierra (el servidor avisa con
  `NotificationClosed`): la alarma **sigue sonando** en el estado y en la tarjeta del Calendario hasta que se conteste
  con un botón o con la CLI. Un botón de una tarjeta ya cerrada se ignora.
- Si el daemon muere con la tarjeta abierta, sus botones dejan de funcionar (solo el daemon escucha
  `ActionInvoked`); la tarjeta del Calendario y la CLI siguen contestando.
- Un segundo `daemon` espera hasta 5 s el lock antes de salir (la CLI lo toma compartido un instante en `wake`, y
  una generación saliente lo suelta con retraso); `Alarm.qml` relanza el daemon hasta 5 veces seguidas, a 2 s, si
  termina (un minuto estable reinicia la cuenta).
- Los despertares del daemon (y del de Pomodoro) pasan por `common::Ticker`: armar de nuevo reemplaza el plazo
  anterior y un durmiente viejo no envía nada. Antes cada señal dejaba un durmiente que enviaba su propio tick.
- **Sin sonido.** Cortetsu no tiene un mecanismo de sonido para notificaciones (el servidor no reproduce nada),
  así que no se añadió uno aquí. Cuando exista, el daemon es el punto donde engancharlo.

### Tarjeta del Calendario

La tarjeta de alarmas ocupa el lugar del Pomodoro (los mismos 204 px): el botón del reloj en la cabecera del
Pomodoro la abre y muestra la hora de la próxima alarma (resaltado mientras suena); el botón del temporizador la
cierra. Lista con interruptor y «Eliminar» por fila, y un formulario de tres campos (hora, días, etiqueta). Intro en
cualquier campo añade; un rechazo del helper se ve bajo el formulario y conserva el texto. En «Días» vacío es todos
los días y `una vez` es `--once`. Mientras suena, la cabecera muestra la alarma con Posponer y Descartar y espera
a que se conteste antes de ofrecer volver al Pomodoro. Es la única UI; el Dashboard no muestra alarmas.

Pruebas: `cargo test` en `desktop-runtime-rs` (unitarias de `alarm.rs`, `desktop-runtime-rs/tests/contracts.rs` para la CLI,
`desktop-runtime-rs/tests/alarm_dbus.rs` con un bus privado y un servidor de notificaciones falso),
`qmltestrunner -input cortetsu/tests/qml/pomodoro` (`tst_AlarmModel.qml`),
`python3 cortetsu/tests/test-alarm-service.py` (servicio real y un solo daemon) y
`python3 scripts/features/test-cortetsu-alarm-card-runtime.py` (tarjeta real, teclado y helper reales). Las dos
últimas piden `dist/native` (`scripts/build-native.sh`).

## Reloj mundial

Tercera tarjeta del hueco inferior derecho del Calendario (Pomodoro, alarmas, reloj mundial): el botón del globo en la
cabecera de Alarmas la abre y el del temporizador vuelve al Pomodoro. Es la superficie de tiempo que ya existe, sin
tarjeta nueva en el Dashboard. La primera fila es «Aquí» (la zona de la máquina) y siguen las zonas elegidas, cada una
con su hora, la diferencia con la local (`+5 h`, `−1 h 30`, `+12 h 45`, «Misma hora») y el día relativo («Ayer», «Hoy»,
«Mañana», «Pasado mañana»). Respeta el reloj de 12 horas de las preferencias.

- **Elegir zonas**: el campo «Ciudad o zona» busca sin red por ciudad, región, país o nombre en español («Nueva York»,
  «Londres», «Bombay») y muestra las coincidencias en la lista; Intro añade la primera, y cada fila tiene su botón
  «Añadir». Escape borra la búsqueda. Intro solo añade la respuesta a lo que hay escrito ahora (la respuesta de una
  consulta anterior se descarta). Máximo 12 zonas; una repetida o con la lista llena avisa («Ya está en la lista»,
  «Máximo 12 zonas…») y no guarda nada. Cada fila tiene «Quitar»; las filas se identifican por zona, así que el tic
  del minuto no les quita el foco ni el desplazamiento.
- **Comparar**: la hora local escrita como `HH:MM` (Intro o el botón) sustituye las horas por su equivalente en cada zona
  («14:00 aquí, allí») hasta pulsar «Volver a la hora actual». Se descarta al ocultar la tarjeta y al cambiar de día. Usa el día de hoy; un hueco de verano se mueve hacia
  delante y una hora repetida toma la primera.
- **Persistencia**: `worldClockZones` (lista de nombres IANA) en `preferences.json`, junto a las demás preferencias
  (`CortetsuConfig`); los nombres no válidos se descartan al leerlos.

El cálculo vive en `cortetsu-worldclock` (`desktop-runtime-rs/src/worldclock.rs`), no en QML, que solo conoce la zona de la
máquina. Lee los archivos TZif de `/usr/share/zoneinfo` (v1 a v3, también la regla POSIX del pie que los archivos
«slim» usan para toda fecha posterior a su último cambio) y no añade dependencias.

```text
cortetsu-worldclock search CONSULTA...                       {"query","results":[{zone,city,region,country,detail}]}
cortetsu-worldclock now [--at ÉPOCA] ZONA...                 {"epoch","local":{...},"zones":[{zone,city,offset,abbr,dst,
                                                              year..second,weekday,nextChange,diffMinutes,dayDelta}]}
cortetsu-worldclock convert [--at ÉPOCA] [--date AAAA-MM-DD] HH:MM ZONA...   lo mismo para esa hora local
```

Una zona desconocida sale como `{"zone","error":"zona desconocida"}` en su lugar; los nombres se validan (`Area/Ciudad`
de letras, cifras y `_+-`) y no pueden salir del árbol de zonas (se rechazan también `posix/` y `right/`). `--at` y `--date` se limitan a 1900-2200. La CLI devuelve 2 ante un uso o una hora no válidos.
`CORTETSU_ZONEINFO` y `CORTETSU_LOCALTIME` sustituyen el directorio de zonas y la zona local (pruebas).

Sin sondeo: el shell pide el informe al abrir la tarjeta y al cambiar la lista, y solo lo repite cuando llega el
`nextChange` más próximo (cambio de horario de verano). Entre medias suma el desfase de cada zona al reloj local, con
un temporizador alineado al minuto que existe solo mientras la tarjeta está a la vista. Una búsqueda o una comparación
es una llamada al helper, sin solapes (la última petición gana).

Límites: la búsqueda cubre `zone.tab` (zonas canónicas con país) más UTC y 30 nombres españoles; una zona que solo
existe como enlace se escribe con su nombre canónico. Un cambio de horario más allá de 800 días no se anuncia
(`nextChange` nulo) y se resuelve en el siguiente informe. Sin `tzdata` instalado la lista de zonas queda vacía y
las pruebas que dependen de él se omiten.

Pruebas: `cargo test worldclock` y `cargo test --test contracts worldclock` en `desktop-runtime-rs` (reglas POSIX, DST
en ambos hemisferios, `America/Costa_Rica`, `Europe/Madrid`, `Asia/Kolkata`, `Pacific/Chatham` con archivos TZif
construidos en la prueba y con los del sistema), `qmltestrunner -input cortetsu/tests/qml/calendar`
(`tst_WorldClockModel.qml`; otra prueba recorre todo `/usr/share/zoneinfo` y exige que cada archivo con pie se lea) y `python3 scripts/features/test-cortetsu-worldclock-card-runtime.py` (tarjeta real,
teclado y helper reales; pide `dist/native`).

## Pruebas

```bash
cortetsu-calendar disconnect
bash cortetsu/tests/test-calendar-readonly.sh
python3 cortetsu/tests/test-calendar-credentials.py
python3 cortetsu/tests/test-calendar-polish.py
python3 cortetsu/tests/test-pomodoro.py                          # helper y daemon, reloj simulado, estado privado
python3 cortetsu/tests/test-calendar-pomodoro-services.py        # servicios reales en Quickshell, HOME privado
python3 cortetsu/tests/test-alarm-service.py                     # servicio de alarmas y su daemon
python3 scripts/features/test-cortetsu-worldclock-card-runtime.py # reloj mundial: tarjeta, teclado y helper reales
QT_QPA_PLATFORM=offscreen qmltestrunner -input cortetsu/tests/qml/calendar
QT_QPA_PLATFORM=offscreen qmltestrunner -input cortetsu/tests/qml/pomodoro
```
