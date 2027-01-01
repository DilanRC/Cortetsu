# Contextos

Estado: instalado el 2026-11-20 y cubierto por pruebas automáticas:
`cortetsu/tests/test-context-model.node.js` (planes, deshacer, validación,
estado, importación) y `scripts/features/test-cortetsu-contexts-runtime.py`
(el servicio contra el `CortetsuConfig` real, con dobles para No molestar,
modo juego, Orbital y el coordinador). Queda la comprobación en la sesión
real de lo asíncrono y del perfil de energía, que las pruebas no tocan a
propósito: ver
[QA_POSTERIOR.md](history/cortetsu-3.0/QA_POSTERIOR.md#contextos-escenarios-sin-ejecutar).

Un contexto es un conjunto con nombre de ajustes que ya existen. Se activa y
se deshace de una vez. No es una autoridad nueva: cada ajuste se escribe a
través de su dueño actual.

| Ajuste | Dueño | Notas |
| --- | --- | --- |
| Tema, movimiento, transparencia, visualizador, avisos, modo privado, Hub (vistas previas, miniaturas, separación entre islas), dashboard | `CortetsuConfig` (`preferences.json`) | El tema se aplica primero, porque `selectTheme` carga el movimiento y la transparencia propios de ese tema |
| No molestar | `Notifs.setDnd` → `cortetsu-notifications dnd` | Asíncrono |
| Modo juego | `GameMode.setEnabled` → `cortetsu-gamemode` | Asíncrono; sus fallos los avisa GameMode |
| Perfil de energía | `CortetsuPower.setProfile` (power-profiles-daemon) | «Rendimiento» se ignora si el daemon no lo ofrece. No toca frecuencias ni otro hardware |
| Pausar fondos animados | `CortetsuContexts.orbitalHold`, al que se enlaza `Orbital.hold` → `heartbeat` del supervisor | El supervisor pausa con el motivo `context` y reanuda al quitarlo. Orbital se crea al arrancar, así que la pausa vuelve con la sesión |

## Una sola autoridad

- Si el coordinador de automatización tiene activo el dominio
  `notifications`, `gamemode` o `power`, el contexto **no** toca ese ajuste y
  lo dice («La automatización conserva: …»). El ajuste aparece como omitido
  en Ajustes → Contextos.
- Al desactivar solo se restauran los ajustes que siguen con el valor que puso
  el contexto. Lo que el usuario cambió mientras tanto se queda como está.
- Cambiar de contexto desactiva el anterior antes de activar el siguiente; nunca
  hay dos instantáneas apiladas.

## Activación por etapas

El orden es siempre el mismo: primero se comprueba que lo que pide se puede hacer (si la
escena se borró, si falta elegir qué monitor es cada uno o si tienes una escena a prueba,
no se cambia nada, sigue el contexto que había y se dice por qué), luego se deja el
contexto anterior, el tema, los demás ajustes, la escena y, al final, lo que
responde otro programa (No molestar, modo juego, perfil de energía). A los 6 s se
vuelve a mirar eso último. Lo que no cambió queda como pendiente con «Volver a
pedir»; lo demás sigue aplicado. Con escena, lo de otros programas se pide cuando la
escena ya está en el disco. Si no se puede guardar, el contexto no se activa y vuelve lo
que había. Si pides otro contexto antes de que acabe, lo que llegue tarde del primero se
deshace.

El estado se lee en Ajustes: «Aplicado», «Aplicado en parte», «Modificado fuera de
Cortetsu», «Pendiente de confirmación» o «No se pudo aplicar».

Un contexto propio puede llevar una escena de este equipo ([SCENES.md](SCENES.md)).
Al exportarlo la escena no viaja. Al salir del contexto se deshace, también después de
reiniciar el shell, salvo que hayas aplicado otra después. De la escena solo vuelve lo
que nadie ha tocado.

También puede elegir una salida de audio. Antes de activarlo se ve qué aplicaciones se
moverían; si la salida no está conectada se deja la que haya, se dice y queda pendiente
con «Volver a pedir». Al salir vuelve la anterior, también después de reiniciar el shell,
salvo que hayas cambiado de salida entretanto o que la anterior ya no esté. No viaja al
exportar: el nombre de un auricular Bluetooth lleva su dirección.

**Ajustes → Audio → Aplicaciones** dice por dónde suena cada una, leído de PipeWire, y con
dos o más salidas deja mandarla a otra. Se pide una vez: si el aparato se va, decide
PipeWire y Cortetsu no insiste.

## Contextos incluidos

| Id | Cambia |
| --- | --- |
| `university` | Sin visualizador, sin aviso de lo que suena, avisos ocultos en pantalla completa, dashboard con clima y sin multimedia |
| `development` | Vistas previas y miniaturas de ventanas, métricas en el dashboard, sin aviso de lo que suena |
| `gaming` | Perfil «Rendimiento» solo con el cargador (si lo conectas a mitad, a los 8 s), modo juego, No molestar, fondos animados en pausa, sin visualizador ni miniaturas, Hub compacto |
| `battery` | Perfil de ahorro, fondos animados en pausa, sin visualizador ni miniaturas, dashboard cada 5 s. El tema no cambia |

Los incluidos no se editan y Ajustes los muestra como una lista de valores;
«Duplicar» crea uno propio editable (32 como máximo), que sí ofrece cada
ajuste con «Sin cambio» y sus valores. Un contexto propio puede renombrarse, ajustar cada valor o dejarlo
«Sin cambio», eliminarse (con confirmación; si está activo se desactiva
antes), exportarse e importarse.

## Estado y formato

`$XDG_STATE_HOME/cortetsu/contexts.json`, `version: 1`:
`custom`, `active`, `applied`, `restore`, `skipped`, y `scene` y `output` con lo justo
para devolverlos. `leaving` es la escena y la salida que el contexto anterior todavía está
devolviendo, y `going` el contexto al que se estaba cambiando. Una generación anterior ignora
los cuatro últimos. Cualquier clave fuera de
`ContextModel.KEYS` se descarta al leer o importar. Un archivo roto o de otra
versión deja los contextos desactivados con un error visible y no se
sobrescribe hasta que el usuario cambie algo.

Exportación: `{ "kind": "cortetsu-context", "version": 1, name, icon,
summary, settings }`. La exportación reemplaza el archivo si existe (la fila
pide confirmación). La importación añade el contexto sin activarlo.

### Qué se guarda antes y qué pasa si falla

Lo que hace falta para volver está en el disco antes de cambiar nada.

| Qué falla | Qué pasa |
| --- | --- |
| No se puede guardar al activar | No se activa y no cambia nada. El contexto que había sigue entero |
| No se puede guardar antes de pedir la salida de audio | Se queda la que hay; «Volver a pedir» la pide cuando se pueda |
| No se puede guardar al final, o al desactivar | El cambio está hecho y Ajustes dice «Falta guardar». **Guardar otra vez** solo escribe el archivo |
| Alguien cambió `contexts.json` por fuera | No se escribe encima hasta que lo confirmes |
| El shell se cierra a mitad | Al volver mira qué llegó a pasar. No repite nada: lo que falte sale con «Volver a pedir» |
| Se cierra mientras devolvía la salida de audio | Si sigue puesta la del contexto, se pide la de antes. Si es otra, es tuya |

«¿Por qué está así?» dice de cada ajuste si está **Aplicado**, **Sin aplicar**, **Falta
guardar** o **En conflicto** (cambió después y se conserva).

## Superficies

- Ajustes → Aplicaciones y servicios → **Contextos**.
- Launcher: una acción por contexto («Contexto: Gaming»; «Salir de Gaming»
  cuando está activo).
- IPC: `cortetsu shell ipc contexts list|active|activate <id>|deactivate|toggle <id>`.

## Reglas, motivos e historial

[RULES.md](RULES.md): qué puede cambiar un contexto por su cuenta, quién manda en
cada ajuste y qué se decidió.

## Archivos

`cortetsu/services/ContextModel.js` (validación y planes, sin efectos),
`cortetsu/services/CortetsuContexts.qml` (aplicación, estado, IPC),
`cortetsu/modules/settings/sections/ContextsSection.qml`, registro en
`PageRegistry.qml` y `SettingsController.qml`, acciones en
`modules/launcher/services/Actions.qml`, y `hold` en
`services/Orbital.qml` y `desktop-runtime-rs/src/orbital_session.rs`.

## Límites conocidos

- Cambiar de tema dentro de un contexto guarda en ese tema los valores de
  movimiento y transparencia que tenía al salir (comportamiento existente de
  `selectTheme`). Al desactivar se vuelve al tema anterior con sus valores.
- DND y modo juego son asíncronos: si el helper falla, el contexto queda
  activo y el ajuste no cambió; al desactivar no se «restaura» nada para él. Salvo en
  los primeros 6 s: lo pedido y aún sin respuesta se pide al revés, para que no llegue tarde.
- No hay activación automática por hora, red o aplicación: el coordinador de
  automatización sigue siendo el único que decide por reglas.

## Rollback

Ir a una generación anterior y volver conserva los contextos: [RUNTIME.md](RUNTIME.md#tus-ajustes-al-ir-y-volver).
`git revert` de los commits de contextos. `contexts.json` es nuevo y una
versión anterior lo ignora; los ajustes que un contexto dejó en
`preferences.json` siguen siendo ajustes normales. Para volver al estado
previo, desactivar el contexto antes del rollback.
