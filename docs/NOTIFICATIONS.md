# Notifications

The Hub opens the compact notification center. On a screen with enough room,
the expand button opens the list and its controls side by side. The search,
groups, and live notifications are shared between both sizes. The next open
from the Hub starts compact.

## What this covers

Everything is first-party Cortetsu code:

- `cortetsu/services/Notifs.qml` owns `org.freedesktop.Notifications` through
  Quickshell's `NotificationServer` and keeps the live list;
  `services/NotifData.qml` is one notification: its popup flag, its expiry
  timer, its actions and its close.
- `cortetsu/modules/notifications/Wrapper.qml` draws the popups and
  `Notification.qml` the card, shared with the notification center,
  `cortetsu/modules/sidebar/Content.qml`.
- `cortetsu/modules/CortetsuNotificationModel.js` holds the rules that need no
  UI: history reconciliation, popup timeout, popup grouping and history order.
- `cortetsu/modules/CortetsuNotifications.qml` is the facade for code under
  `modules/` (the Hub badge, DND, history, IPC `cortetsu-notifications`). It
  reads `notifs.json` and `notification-status.json` and mutates them only
  through `cortetsu/bin/cortetsu-notifications`, a native CLI
  (`cortetsu/notification-helper`, tested in `cortetsu/notification-helper/tests/owner.rs`).

## Grouping

**Popups.** The popups of one app share one slot of the stack
(`popupSlots`). The newest is the front card and shows `+N`; that button opens
the group, up to five cards, and says how many more wait in the center. A slot
sits where its newest notification is. A critical notification never groups,
and neither does one without an app name.

- Expiry is per notification. A card behind the front one leaves the stack at
  its own deadline and `+N` goes down; it stays in the history.
- While the pointer is on a slot, or the keyboard is on one of its buttons or
  on another of its cards, the order of the cards shown does not change and a
  newer notification goes last, so a click cannot land on another
  notification's action. The cards of an open group do not expire during that
  time. Each card holds its notification separately (`NotifData.setInteracting`),
  so a card on another screen cannot resume that expiry.
- The input region is the stack as drawn: it grows when a group opens.

**History.** The center orders its live notifications and the ones saved by
another session by day, newest first, and inside a day by app
(`groupByDayApp`). Day headings («Hoy», «Ayer», the date) are left out when
everything is from today. A live group folds by day and app; muting is still
per app.

Checks: `cortetsu/tests/qml/policy/tst_NotificationGroups.qml` (the rules),
`scripts/features/test-cortetsu-notification-groups-runtime.py` (popups in both
densities and the center) and
`scripts/features/test-notification-input-region-runtime.py` (the region).

## State and history file

`cortetsu/modules` may never `import qs.services` (enforced by
`scripts/features/test-zero-caelestia-gate.py` and
`scripts/features/test-cortetsu-notifications.py`), so
`CortetsuNotifications.qml` cannot read the live `Notifs` list. `notifs.json`
under `$XDG_STATE_HOME/cortetsu` is the bridge:

- `services/Notifs.qml` sends what changed since its last save to
  `cortetsu-notifications patch` (300 ms debounce): the entries that arrived or
  changed and the ids that were closed. It restores the file on start, without
  invocable actions. A popup that expires changes nothing in the file and saves
  nothing.
- The owner answers with the count, the MD5 of the file before and after, and
  the submitted ids that did not stay. While the MD5 is the one it knows,
  neither Notifs nor `CortetsuNotifications` parses the file again; with
  another one, another writer edited it and it is read whole. Only Notifs
  compares the file with that MD5, once per change, and tells the facade the
  count: every whole read is a copy of the history in memory, and with 1000
  entries two per arrival made Qt collect on each of them. The facade parses
  the file while the center shows the saved list (`readHistory`).
- When the file changes, Notifs closes each notification that its last
  confirmed save or read listed and the edit removed. One that arrived after
  that is never closed by a stale read. «Clear all» is a separate revision in
  `notifs-clear.json`; an empty array alone is not a clear. An unreadable file
  is ignored.
- The file is still one JSON array, newest first, so an older generation reads
  it. `cortetsu-notifications merge`, the whole-history save those generations
  call, stays in the helper because every generation shares it.
- The history holds 2048 entries and 1 MiB. Ajustes › Notificaciones ›
  Historial can lower it in total (`notificationHistoryLimit`) and by app
  (`notificationHistoryAppLimit`); 0, the default, sets no other limit, so an
  update never deletes anything. The owner drops the oldest and the center
  closes them.
- Snapshot ids are `<arrival ms>-<server id>`, because the server restarts its
  ids at 1 and would collide with restored entries.

`scripts/features/test-notification-history-runtime.py` checks this end to
end in a nested Hyprland with a private session bus.

## Popup contract

Popups are drawn by `notifications/Wrapper.qml` inside each monitor's drawers
window (`drawers/Panels.qml`), and `drawers/Regions.qml` cuts their rectangle
into the window's input mask. Toasts from the shell itself are a different
surface, drawn by `BottomHub.qml`.

A click opens a card, Escape on a focused card dismisses it, and the card keeps
one hover island across its body and actions. The timeout of a card pauses
while the pointer or the keyboard is on it: the same `interactionActive` flag
drives the model's expiry timer, so a popup cannot leave under an active action
row.

The backend popup timeout follows the freedesktop `expire_timeout`: a positive
value is used as sent, `0` keeps the popup until it is dismissed, and `-1` (what
`notify-send` and most clients send) uses `notificationDefaultExpireTimeout`
(5000 ms by default), or never expires when `notificationExpire` is off.
`CortetsuNotificationModel.popupTimeout` holds the rule;
before it, `-1` popups never expired. An expired popup stays in the history.

Fullscreen is decided by screen. One that shows a fullscreen window drops a
`-1` popup after `notificationFullscreenExpireTimeout` (2000 ms), or draws none
with «Ocultar en pantalla completa»; the other screens keep it for its whole
time (`popupTimeouts`, `popupsOn`). When every screen that shows popups is
fullscreen, the shorter time is the popup's own, and with that option on the
notification goes straight to the history.

## Popup density

Ajustes › Notificaciones › «Estilo de los avisos» chooses how the popups are
drawn (`SurfaceRegistry.js`, component `notifications`; IPC
`variants set notifications standard|compact`). Both are the same card,
`notifications/Notification.qml`, with the same hover island, lock, actions,
media controls and progress; only its density changes:

- **Completos** (`standard`, default): title on up to two lines, sender,
  message, picture and the sender's actions.
- **Compactos** (`compact`): the title on one line and the sender with the
  message on the next, about 54 px a card instead of ~140. The picture and the
  actions wait until the card is hovered or the keyboard is on it or on one of
  its buttons; opening it (click, Enter, Space) shows the full card. A progress
  bar or a player's controls keep their row. A critical notification is always
  the full card, so its actions show. «Abrir avisos expandidos» opens every
  popup, so with it on the density has no visible effect.

The notification centre's history always lists the full card. Checks:
`test-cortetsu-notice-cards-runtime.py` (the card in both densities) and
`test-cortetsu-notification-variants-runtime.py` (the picker and the saved
choice); `cortetsu realm qa` captures a popup in each density every round.

## What is out of scope

- Grouping by conversation or thread. The freedesktop protocol has no thread
  id; the app name is the only key every sender provides.
- Actions on a restored notification. The D-Bus object does not survive the
  shell, so a restored entry can only be read and dismissed.

## DBus notification ownership (runtime verification)

After promoting the Cortetsu runtime, the active owner was rechecked on the
real session. The first check found a competing `mako` process even though its
user unit was disabled, so the test stopped that already-running unit before
reloading Cortetsu:

```
$ systemctl --user stop mako.service
$ cortetsu shell reload
$ busctl --user status org.freedesktop.Notifications
PID=<current Cortetsu qs PID>
Comm=qs
CommandLine=/usr/bin/qs -p /home/dilan/.config/quickshell/cortetsu/current -n
```

Quickshell's `NotificationServer` is therefore the live backend in the
promoted session while `mako` remains inactive. A real `notify-send`
notification was rendered in the Cortetsu notification center and expired from
the popup collection after its configured timeout. The service remained at
`NRestarts=0`, `ExecMainStatus=0`, with no new QML warnings or errors.

The ownership check is part of the runtime contract: if another daemon claims
`org.freedesktop.Notifications`, Cortetsu cannot receive the live event.

Disabling `mako.service` was not enough. mako ships
`/usr/share/dbus-1/services/fr.emersion.mako.service` with
`SystemdService=mako.service`, so the first notification sent before the shell
registers the name activates mako and it keeps the bus (EVIDENCIA F06).

`install-cortetsu.sh` calls `mask_rival_notification_daemon`
(`scripts/lib/notification-owner.sh`), which masks that one user unit with
`--now`, so a running mako stops too. mako stays installed; no generic unit or
D-Bus file is touched. A notification sent in the startup window now fails
instead of starting a rival server.

If mako held the bus during the install, the running shell never got the name
and does not retry. The installer prints a hint to run
`systemctl --user restart cortetsu-shell` rather than restarting the shell
itself. Masking blocks only systemd activation: a mako started by hand or from
`exec-once` would still win (the repo starts none, and the live check below
fails in that case). Revert with `systemctl --user unmask mako.service`.

`scripts/features/test-notification-owner.py` runs that function against a fake
systemctl and, on a live session, checks that the bus owner is
`cortetsu-shell.service`.

```sh
# Confirm current owner if the runtime is rebuilt:
busctl --user list | grep -i notif
busctl --user status org.freedesktop.Notifications
```

`CortetsuNotifications.qml` and `cortetsu-notifications` continue to use the
Cortetsu XDG-state boundary for history, DND and external actions.

## Shared toast channel with Pomodoro

`cortetsu/bin/cortetsu-pomodoro` does not call DBus/`notify-send` directly. It
writes `$XDG_STATE_HOME/cortetsu/pomodoro-notification.json`
(`write_event`/`event_path`), which `cortetsu/modules/BottomHub.qml` watches
and renders via `Toaster.toast(event.title, event.message, "timer")` — the
same `Toaster` singleton the patched `Notifs.qml`/`GameMode.qml` use for DND
and game-mode toasts (`toastDndChanged`, `toastGameModeChanged`). One toast
channel, confirmed by reading both call sites; no duplicate toast pipeline
was introduced.

## Cierres inesperados

Ajustes › Notificaciones › «Avisar si un programa se cierra solo» (`crashNotice`, apagado
de serie). Encendido, `modules/CrashWatch.qml` vigila con inotify la carpeta donde
systemd deja los volcados y ejecuta `cortetsu-crash notice` cuando cambia. No queda
ningún proceso en marcha. Apagado, `shell.qml` ni siquiera carga el archivo.

- Avisa una vez por programa y vuelve a hacerlo tras una hora sin caídas. Los volcados
  de otros usuarios (contenedores incluidos) y un `Ctrl+\` no avisan.
- **Ver traza** abre el informe en una terminal. **Diagnosticar** lo enseña y pregunta a
  qué agente enviarlo (Claude Code o Codex); con Intro no se envía nada.
- Los 20 últimos informes están en `~/.local/state/cortetsu/crashes/`, solo legibles por
  ti, porque el journal rota en horas. No guardan los argumentos ni el entorno del
  programa. La traza puede llevar rutas y nombres: léela antes de enviarla.
- El shell responde a los dos botones (`CortetsuProcessLauncher.crashReport`): quien
  envió el aviso ya no existe.

Prueba: `scripts/features/test-crash-notice.py`. Para quitarlo, apaga el interruptor y
borra esa carpeta.

## Órdenes largas

Ajustes › Notificaciones › «Avisar al terminar una orden larga» (`longJobSeconds`, 0 y
«Nunca» de serie; 10 s, 30 s, 1 min o 5 min). Vale para kitty con Fish.

- Avisa solo si no estás en esa terminal, sea porque el foco está en otra ventana o
  porque la orden quedó en otra pestaña. Dice cómo acabó, cuánto tardó y en qué carpeta;
  «Ir a la terminal» vuelve a la pantalla, la ventana y la pestaña.
- Solo nombra el programa. Los argumentos pueden ser privados y los avisos se guardan. Si
  no distingue el nombre con seguridad, dice «Orden».
- Encender crea un enlace, `~/.local/share/fish/vendor_conf.d/cortetsu-long-jobs.fish`, a
  un archivo de la generación (`data/long-jobs.fish`): no se edita tu configuración de
  Fish. Vale para las terminales que abras después. Apagar quita el enlace, y las que ya
  estaban abiertas callan al momento.
- No hay procesos: Fish mide cada orden y kitty sabe si tiene el foco (OSC 99). Añade
  5 µs a una orden corta y 0,25 ms a una larga.
- Dentro de tmux y en otras terminales no hace nada.
- Mientras una orden corre, el equipo se suspende como siempre: Fish no sabe de antemano
  cuál será larga, y proteger todas costaría un proceso por orden. «Mantener despierto»,
  en los ajustes rápidos, sigue ahí para eso.

Pruebas: `scripts/features/test-long-jobs.py` y, con kitty en dos pantallas,
`test-long-jobs-nested.py`.

## Agentes que te esperan

Ajustes › Notificaciones › «Agentes que te esperan». Conecta Claude Code, Codex o los dos;
ninguno de serie. El Hub enseña entonces el proyecto cuya sesión necesita tu respuesta
(mano) o ha terminado (marca), o cuántas esperan. La etiqueta emergente las nombra todas,
con su hora, y un clic lleva a la ventana de la primera: antes las que no pueden seguir.

- Conectar añade ganchos a `~/.claude/settings.json` o `~/.codex/hooks.json`. Ajustes
  enseña antes el archivo, los momentos y la orden exacta, y pide confirmar. Codex, además,
  te pide aprobarlos con `/hooks`. Vale para las sesiones que abras después.
- Desconectar devuelve el archivo byte a byte. Si su programa lo cambió entretanto, quita
  solo lo nuestro. Un archivo que no es JSON válido no se toca y se dice.
- No aparece lo que tienes delante, y verlo lo retira. Una ventana con varias sesiones
  (pestañas, la aplicación de escritorio) cuenta como una: si la tienes delante, el Hub no
  dice que otra de sus sesiones espera. En kitty llega a la ventana, no a la pestaña.
- Si un programa tiene varias ventanas, va a la que tenías delante al escribir por última
  vez en esa sesión; si aún no has escrito, a la última que usaste.
- Dentro de tmux o por SSH se dice quién espera, pero no hay ventana a la que ir.
- Se guarda quién, en qué carpeta, desde cuándo y en qué ventana, en
  `$XDG_RUNTIME_DIR/cortetsu`. Nunca lo que se pregunta ni lo que respondes.
- No hay procesos residentes. Cada gancho tarda unos 4 ms y el agente no espera por él,
  salvo al interrumpir o cerrar una sesión. Sin nadie conectado no se vigila nada.
- Si vuelves a una generación sin `cortetsu-waiting` o quitas Cortetsu, los ganchos que
  queden no hacen nada. Para quitarlos sin Ajustes: `cortetsu-waiting disconnect claude`
  (o `codex`) antes de volver. Con esa orden, la carpeta deja de vigilarse la próxima vez
  que abras esa página de Ajustes.

Pruebas: `scripts/features/test-waiting-agents.py` y, con un clic real en dos pantallas,
`test-waiting-agents-nested.py`.

## Redes que piden iniciar sesión

Cuando NetworkManager detecta un portal cautivo, un aviso lo dice con el nombre de la
red y el botón **Abrir la página**. El mismo botón está en la ventana de red del Hub.
Nada se abre solo.

La página es la que NetworkManager ya usa para comprobar la conexión
(`ConnectivityCheckUri`): la red la sustituye por la suya. Cortetsu no hace ninguna
petición propia, así que con esa comprobación desactivada no hay aviso.

## Botón de la acción por defecto

La acción de pulsar el propio aviso (`default`) suele llegar sin texto. Si es la única,
la tarjeta la ofrece como «Abrir»; si el aviso trae otros botones, no se dibuja.

## Alarms use the notification server

Unlike Pomodoro, `cortetsu-alarm daemon` does call `org.freedesktop.Notifications.Notify` (on the session bus, with
a critical urgency and the actions `snooze` and `dismiss`) because a toast has no buttons. The shell's own `Notifs`
server (`actionsSupported: true`) draws the card; the daemon listens for `ActionInvoked` for the notifications it
opened and answers through the alarm state. See docs/CALENDAR.md, section Alarmas.

H-45 connects `toastDndChanged` to DND state changes, `toastNowPlaying` to
MPRIS track/playback changes, and the keyboard toast preferences to the
existing `hyprctl -j devices` state watcher. Keyboard state is polled while a
status popup watches it or any keyboard toast preference is enabled. The
initial probe and keyboard-device replacement establish a baseline without
announcing a change.

## Status

Notifications 2.0 (QML Next phase 4, 2026-12-15): popup grouping by app and
history grouping by day and app, on top of the two popup densities of phase 3.
