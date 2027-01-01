# Reglas, motivos e historial de decisiones

Todo vive en Ajustes → Automatización. Desde el lanzador se llega escribiendo «por
qué».

## Reglas

Una regla dice cuándo, solo si, excepto si, y qué. El archivo es
`$XDG_CONFIG_HOME/cortetsu/rules.json` (`schema: 1`, 24 reglas como máximo).

| Parte | Valores |
| --- | --- |
| Cuando | Se desconecta o conecta el cargador, la batería baja de un nivel, empieza o termina un juego de Steam, cambia el contexto, se conecta o quita un monitor |
| Solo si / Excepto si | Con batería, con un juego abierto, con un monitor externo, contexto activo, horario (puede cruzar la medianoche) |
| Entonces | Contexto, No molestar, modo juego, perfil de energía, proponer una escena, avisar |

- Una regla recién encendida actúa cuando ya está guardada en el disco. Una recién
  apagada deja de actuar en el momento, aunque el guardado falle; la sección lo dice y
  ofrece guardar otra vez o descartar.
- Un archivo dañado, incompleto o más nuevo no se modifica. Lo que se pudo leer se ve
  con las reglas apagadas, y se recupera como las [escenas](SCENES.md#archivo).
- Dos reglas con el mismo identificador apagan todas hasta que decidas. En la copia
  recuperada, la que esta versión entiende recibe otro; la que es de una versión más nueva
  no se toca, y si son dos de esas solo cabe la primera.
- No ejecuta órdenes ni texto. Para eso están los [hooks](HOOKS.md), que siguen aparte.
- Nace apagada. Una acción o un suceso que esta versión no conoce deja la regla
  apagada y el archivo la conserva entera.
- El nivel de batería cuenta al cruzarlo, no mientras se está por debajo.
- «No repetir antes de» descarta repeticiones. Un reloj que retrocede no la silencia.
- Si dos reglas piden lo contrario en el mismo suceso, gana la de más prioridad.
- Lo que el coordinador de automatización tiene activo no se toca.
- Una regla que se dispararía a sí misma, sola o a través de otra, no se puede encender.
- Al apagarla o borrarla devuelve lo que cambió y sigue igual. Lo que cambiaste
  después se queda.
- Los cinco segundos que siguen al arranque no disparan nada: lo primero que se lee es
  cómo estaban ya las cosas. Pasar de un contexto a otro cuenta como un solo cambio.
- Si falta un dato (sin batería, por ejemplo) la condición es desconocida y la regla no actúa.

## Probar sin cambiar nada

«Probar» pasa el suceso, una ráfaga de dos repeticiones y un reloj atrasado una hora
por `RuleModel.step`, la misma función que decide de verdad. No escribe nada. «Comparar
con» enseña cada regla sola y las dos juntas, con el mismo reloj y los mismos datos.

## ¿Por qué está así?

Para cada ajuste que algo puede cambiar solo: el valor real, el pedido si es distinto,
y quién lo puso (la automatización, una regla o un contexto). También la escena y la salida
de audio que puso el contexto activo. Si nadie lo tiene
apuntado dice «Origen desconocido». Nunca se lo atribuye a la persona.

## Decisiones recientes

Las últimas 200, en memoria. Al cerrar sesión se olvidan. Solo entran códigos e
identificadores de Cortetsu: ni rutas, ni títulos, ni aplicaciones, ni redes, ni texto.
Pulsar una abre la regla o el contexto que la tomó, si aún existe. Se pueden pausar, filtrar, guardar en un JSON o borrar. Borrar las quita de todas las
vistas, incluidas las del coordinador, y no cambia ningún ajuste.

## Archivos y pruebas

| Archivo | Papel |
| --- | --- |
| `services/RuleModel.js` | Decide. Sin efectos |
| `services/CortetsuRules.qml` | Escucha, ejecuta y guarda |
| `services/DecisionLog.qml` | Historial |
| `modules/settings/sections/{RulesGroup,WhyGroup,DecisionsGroup}.qml` | Interfaz |

`cortetsu/tests/test-rule-model.node.js` y
`scripts/features/test-cortetsu-rules-runtime.py`.

## Revertir

Apaga las reglas o borra `rules.json`. Sin reglas encendidas no se escucha nada.
