# Energía, suspensión e inactividad

Cortetsu es el único dueño de las acciones por inactividad. No corre hypridle ni
ninguna unit de inhibición permanente.

## Quién hace qué

| Pieza | Responsabilidad |
|---|---|
| `services/CortetsuSession.qml` | Pregunta a logind `CanSuspend`, `CanHibernate` y `CanSuspendThenHibernate` (al cargar, al abrir el menú de sesión, al reanudar y antes de actuar por batería crítica). `request(modo)` pide solo el modo nombrado y devuelve `false` si logind respondió que lo rechazaría; una respuesta desconocida no bloquea la petición. `sleepState` separa «pedido» de «durmiendo», con una sola petición a la vez. Emite `aboutToSleep`/`resumed` desde `PrepareForSleep` y `sleepFailed` si logind rechaza la petición o no empieza en 30 s. |
| `modules/IdleMonitors.qml` | Las entradas de `idleTimeouts` (`lock`, `dpms`, `suspend` u otra acción) con `IdleMonitor` (ext-idle-notify, sin sondeo). Bloquea antes de dormir y retiene un inhibidor `delay` de logind mientras la sesión está desbloqueada. |
| `modules/CortetsuIdleInhibitor.qml` | Interruptor keep-awake. Desactivado al arrancar el shell. |
| `modules/session/Content.qml`, `launcher/services/Actions.qml` | Menú de sesión y acciones del launcher (`suspend`, `hibernate`, `suspendThenHibernate`). Un modo que logind no admite se muestra deshabilitado con el motivo. |
| `modules/BatteryMonitor.qml` | Batería crítica (3 % o menos, descargando): avisa y a los 5 s pide a logind hibernar; si no se puede, suspender. [Cuándo no lo hace](#batería-crítica). |

## Batería crítica

Avisar no compromete a dormir. Al acabar los 5 s, `CortetsuPower.verify()` lee otra vez
UPower por D-Bus, porque las propiedades guardadas conservan su último valor si UPower
se va, y solo una lectura válida que siga en 3 % o menos y descargando pide el sueño.

| Durante los 5 s | Qué pasa |
|---|---|
| Se enchufa, o el nivel se corrige a más de 3 % | se cancela; una nueva bajada vuelve a avisar |
| Se pierde la lectura o UPower no responde | se cancela y avisa «No se pudo comprobar la batería»; pregunta cada 30 s y, si vuelve y sigue crítica, empieza de cero |
| Ya hay un sueño pedido sin respuesta | no se pide otro ni se cambia de modo |

Una lectura fuera de rango o de una batería que ya no está (`IsPresent`) no es 0 %: es
desconocida. Los avisos dicen «Hibernación solicitada» porque aceptar la petición no es
dormir. Si logind la rechaza o no hace nada, el aviso pide conectar el cargador y no se
prueba otro modo. Casos: `cortetsu/BatteryMonitorFixture.qml` (C01 a C08) y
`cortetsu/SessionSleepFixture.qml`.

## Keep-awake

Pausa las acciones de inactividad de Cortetsu (bloqueo, pantalla y suspensión).
No es un inhibidor de logind, así que una suspensión pedida por el usuario sigue
funcionando. Tampoco frena un `IdleAction=` de `logind.conf` (por defecto
`ignore`). Hyprland ignora los inhibidores de inactividad de superficies
layer-shell; por eso la versión anterior, un `IdleInhibitor` sobre un
`PanelWindow` invisible, no impedía nada.

- Barra inferior (StatusPill «Activo»), Utilidades, OSD y Ajustes › Energía.
- `SUPER + ALT + K` (`kbKeepAwake` en `variables.lua`).
- IPC: `qs ipc call keepAwake toggle|enable|disable|isEnabled`.

Las aplicaciones que inhiben la inactividad desde una ventana normal (vídeo,
reuniones) se respetan porque los monitores usan `respectInhibitors: true`.

## Política de inactividad (Ajustes › Energía › Reposo)

| Ajuste | Preferencia | Por defecto |
|---|---|---|
| Bloquear tras inactividad | entrada `idleAction: "lock"` de `idleTimeouts` | 15 min |
| Apagar la pantalla | entrada `idleAction: "dpms"` | ninguna (nunca) |
| Suspender | entrada `idleAction: "suspend"` | ninguna (nunca) |
| Suspender solo con batería | `idleSuspendOnBatteryOnly` | sí |
| Evitar reposo en pantalla completa | `idleInhibitWhenFullscreen` | sí |
| Evitar reposo con audio / cargando | `idleInhibitWhenAudio` / `idleInhibitWhenCharging` | sí / no |

Audio, carga y pantalla completa (en el monitor enfocado) retienen el apagado de
pantalla y la suspensión, nunca el bloqueo: dejar música sonando no deja la
sesión abierta. Solo keep-awake pausa el bloqueo.

La suspensión por inactividad nunca ocurre con una salida que no sea un panel
interno (`eDP`, `LVDS`, `DSI`), así que un escritorio o una salida virtual no
se suspenden solos. La política de la tapa la fija logind (`HandleLidSwitch`), no Cortetsu.

`IdleMonitor.timeout` está en segundos. `idleTimeouts` guarda milisegundos y
`IdleMonitors` los divide entre 1000. Antes se pasaban sin convertir: los
900000 ms del bloqueo eran 900000 s (10 días) y el bloqueo automático nunca
ocurría.

## La tapa

**Qué hace la tapa (solo lectura).** Ajustes › Energía, grupo «Tapa» (solo en
portátiles), lee de logind por D-Bus (`busctl GetAll` de
`org.freedesktop.login1.Manager` y `ListInhibitors`): `HandleLidSwitch`,
`HandleLidSwitchExternalPower`, `HandleLidSwitchDocked`, `LidClosed`, `Docked` y
los inhibidores activos. Un valor que no se leyó (consulta fallida, salida que no
es JSON, o el bus sin responder en 6 s) se muestra como «Desconocido», y una
lectura buena no sobrevive a un fallo posterior. `HandleLidSwitchExternalPower`
vacío es un valor leído: logind usa entonces el de `HandleLidSwitch`. Cortetsu no
cambia la política de logind.

**Pantalla interna con la tapa cerrada.** Con `HandleLidSwitchDocked=ignore`, cerrar
la tapa con un monitor externo no suspende, pero eDP-1 seguía siendo una salida
activa: su workspace y el foco se quedaban tras la tapa cerrada. `LidMonitor`
(`modules/LidMonitor.qml`) pide a `cortetsu-display-transaction lid` que concilie
la tapa, el ajuste y las salidas, y el comando es idempotente:

- Tapa cerrada y otra salida activa: apaga la salida interna (`eDP-*`, `LVDS-*`,
  `DSI-*`; Hyprland mueve sus workspaces y el foco a la externa) tras guardar su
  regla (modo, posición, escala, transform y color) en
  `$XDG_RUNTIME_DIR/cortetsu-display-lid.json`.
- Tapa abierta, ajuste desactivado o ninguna salida externa activa (se ignora la
  salida virtual `FALLBACK` de Hyprland): la reactiva con esa regla y
  `disabled = false`, y borra el estado.
- Sin salida externa no toca nada: suspender es cosa de logind. Si logind no
  responde o la tapa figura abierta, tampoco toca nada.

Se vuelve a pedir al iniciar el shell, al cambiar `LidClosed`, al reanudar y
cuando cambia la lista de salidas (hotplug), así que quitar el HDMI con la tapa
cerrada devuelve la interna. Ajuste: `lidInternalOffWithExternal` (por defecto
activado, «Apagar la pantalla interna con la tapa cerrada»). El estado vive en
el directorio de runtime: un reinicio de Hyprland o de la sesión lo descarta y
la configuración vuelve a mandar.

Qué cuenta como salida externa: una salida viva que no sea un panel interno ni
virtual (`HEADLESS-*`, `WL-*`, `X11-*`, `WAYLAND-*` y la `FALLBACK` de Hyprland).
`IdleMonitors.hasExternalScreen` usa la misma lista. Despertar la interna no
espera nunca a una vista previa de Pantallas ni a un diario ilegible; apagarla
sí espera a que no haya vista previa. `--policy` solo acepta `on` u `off`. El
shell no pregunta hasta que las preferencias están cargadas. Mientras la interna
está apagada por la tapa, la sonda de pantallas (`cortetsu-display-probe`) la
informa como activa con su regla guardada, de modo que un cambio hecho en
Pantallas nunca guarda `disabled = true` en `hypr-user.lua`.

Recuperación: depende de que el shell corra. Si `cortetsu-shell` está parado
con la interna apagada, vuelve al abrir la tapa solo cuando el shell vuelve a
arrancar; mientras tanto `cortetsu-display-transaction lid --policy off` la reactiva a mano.

Límites: la regla se restaura tal como era al apagarla y se vuelve a leer en
cada apagado. Solo se conserva lo que Hyprland lista (modo, posición, escala,
transform), el `mirror` (por nombre) y `bitdepth`, `vrr` y `cm` de
`hypr-user.lua`; otros campos de la regla y una posición `auto` se restauran como
posición explícita o por defecto. Duplicar: si el panel es el destino de un
duplicado vuelve duplicando, y si el origen ya no está al despertar vuelve solo;
si una salida duplica el panel, cerrar la tapa no lo apaga (es su única fuente y
la externa se quedaría sin imagen; ver `docs/DISPLAY_MANAGER.md`). Si mientras la tapa
estaba cerrada se cambió la distribución del monitor externo, al abrir puede
quedar un solape que Hyprland avisa; se corrige en Pantallas.

Hyprland 0.56 (Lua): `hl.monitor({ output, disabled = true })` apaga; una regla
normal posterior no reactiva, hace falta `disabled = false` explícito (el nombre
`disable`, que usaba el plan de pantallas, lo rechaza). Ambas formas están
cubiertas en `test-display-lid-nested.py`.

## Este equipo

Solo hay zram como swap y ninguna configuración `resume=`, así que logind
responde `na` a hibernar y a suspend-then-hibernate. `SUPER + SHIFT + L`
suspende a RAM. Cuatro dedos hacia abajo abren el menú de sesión en lugar de
suspender, para que un gesto accidental, también jugando, no duerma el equipo.
El mismo menú, el del botón de apagado de Bottom Hub, se abre con `SUPER + X`
o `CTRL + ALT + Delete` (`kbSession`). Redimensionar ventanas queda en
`SUPER` + arrastre con el botón derecho.

## Migración y reversión

`install-cortetsu.sh` desactiva `cortetsu-keep-awake.service` y la renombra a
`cortetsu-keep-awake.service.retired` en `~/.config/systemd/user/`. Para
volver al comportamiento anterior:

```sh
mv ~/.config/systemd/user/cortetsu-keep-awake.service.retired ~/.config/systemd/user/cortetsu-keep-awake.service
systemctl --user daemon-reload
systemctl --user enable --now cortetsu-keep-awake.service
```

Apagar la pantalla y suspender no existen hasta que se eligen en Ajustes.
Borrar esas entradas de `idleTimeouts` en `~/.config/cortetsu/preferences.json`
las desactiva. La conversión de milisegundos no tiene interruptor: es la
corrección del bloqueo.
