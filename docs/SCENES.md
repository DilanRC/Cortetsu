# Escenas

Una escena guarda dónde va cada widget y qué islas del Hub se ven en cada pantalla. Se
prueba sobre el escritorio real antes de quedarse con ella, y se deshace de una vez.

Está en Ajustes → Apariencia → Fondo y widgets → Escenas.

## Qué guarda y qué no

| Guarda | No guarda |
| --- | --- |
| Tipo, tamaño, ancla y distancia de cada widget | El texto de las notas |
| Orden de las islas del Hub y partes ocultas | Rutas, comandos, cuentas ni el fondo |
| El papel de cada pantalla: la del portátil, la segunda, la tercera | El modelo o el número de serie del monitor |
| El identificador del tema, como referencia | Resolución, escala y frecuencia |

La resolución y la frecuencia siguen en Ajustes → Pantallas, con su propia cuenta atrás.
Aplicar una escena no cambia el tema.

Qué monitor hace de «segunda pantalla» en este equipo queda en `local`, dentro del mismo
archivo, y nunca se exporta.

## Probar, quedarse, deshacer

1. **Probar** abre el editor con la escena puesta. Nada se ha guardado: Escape, «Descartar»
   o cerrar el shell devuelven el escritorio de antes.
   El resumen va pantalla por pantalla.
2. **Aplicar** (Intro) la escribe de una vez. En el historial del editor es un solo paso.
3. **Deshacer**, en Ajustes, devuelve lo que la escena cambió. Lo que hayas movido después
   se queda donde lo pusiste, y el texto de una nota también.

Aplicar y deshacer escriben dos archivos: primero las preferencias y luego la biblioteca.
Solo se dan por hechos cuando los dos están en el disco. Si uno falla, el escritorio vuelve
a como estaba y el paso de deshacer que había se conserva.

Un widget que está en el escritorio y no en la escena se oculta; no se borra. Uno que no
cabe baja de tamaño, y si no cabe ni en el pequeño se deja fuera y se dice.

## Cuando cambian las pantallas

- Si falta una, la escena se aplica sin ella y su distribución se conserva. Al volver, un
  aviso y una fila en Ajustes ofrecen colocarla. No se mueve sola.
- Si se conecta o se quita un monitor durante la prueba, el plan se calcula otra vez.
  Nunca se aplica uno hecho para otras pantallas.
- Dos monitores que dicen lo mismo de sí mismos no se distinguen a ciegas: el editor
  pregunta cuál es cuál.

## Archivo

`$XDG_CONFIG_HOME/cortetsu/scenes.json`, `schema: 1`, hasta 32 escenas. Se escribe de forma
atómica y solo cuenta como guardado cuando se relee del disco.

Si el archivo está dañado, vacío, incompleto, sin permiso o es de un formato más nuevo, no se
escribe encima: se muestra en solo lectura lo que se pudo leer y cuántas escenas faltan. Desde
ahí puedes:

- **Volver a leer**, si ya lo arreglaste.
- Si un enlace con una pantalla, un proyecto o una lista no se entiende, dice cuántos son.
- **Guardar copia recuperada** en `scenes.recuperada-FECHA.json`, sin tocar el original.
- **Usar lo recuperado** (o **Empezar de cero**). Antes deja el original, byte a byte, en
  `scenes.original-FECHA.json`. Las dos copias quedan legibles solo para ti.

Lo que otra versión de Cortetsu añada al archivo, en la raíz o en los datos de este equipo,
se queda donde estaba y vuelve con él. No se usa y no sale al exportar una escena.

Un cambio hecho desde fuera mientras el shell estaba abierto se detecta al guardar: ninguno de
los dos se pierde y la sección pide volver a leer. Las reglas siguen el mismo contrato
([RULES.md](RULES.md)).

### Si el shell se cierra a mitad

Antes de la primera escritura se guarda `$XDG_STATE_HOME/cortetsu/scene-step.json` con lo que
la escena mueve, antes y después, sin el texto de tus notas. Al terminar queda vacío. En el
siguiente inicio decide lo que haya en el disco:

| Lo que hay en las preferencias | Qué pasa |
| --- | --- |
| Lo de antes | No se aplicó nada; se olvida |
| Lo de la escena | Se completa la biblioteca y puedes deshacerla |
| Una mezcla, porque algo cambió después | Ajustes pregunta: volver atrás o dejarlo así |
| La escena no movía nada, solo cambiaba cuál está puesta | Lo decide la biblioteca, y se completa |

Si la biblioteca dice otra escena que nadie esperaba, es un cambio tuyo y se respeta. El
archivo se vacía cuando los dos se pueden volver a leer y dicen lo mismo: un segundo cierre
durante la reparación empieza otra vez desde lo que haya. Repetir el arranque no escribe nada.

- **Biblioteca en solo lectura.** No se aplica ninguna escena. Deshacer sí funciona: devuelve
  el escritorio, Ajustes dice «Deshecha en pantalla · guardado pendiente» y lo anota en
  cuanto se pueda escribir.
- **`scene-step.json` dañado o de una versión más nueva.** No se toca ni se aplican escenas
  hasta que pulses **Olvidarlo** en Ajustes → Fondo y widgets.
- **Corte de corriente.** Las pruebas cortan el proceso, no la corriente. Qt sincroniza cada
  archivo antes de cambiarlo por el anterior, pero no la carpeta: el último cambio podría
  perderse, no quedar a medias.

## Traer una escena

El archivo se lee en memoria (hasta 128 KiB) y Ajustes enseña tres listas antes de guardar
nada: «Se añadirán», «Se ajustarán» y «No disponibles». «Añadir» la suma a la biblioteca con
un identificador propio, aunque ya haya otra con el mismo nombre. No la aplica ni cambia
ningún contexto.

## Posición

Las coordenadas son un ancla (nueve posibles) y una distancia en píxeles lógicos desde el
área útil, que deja 24 px de margen y descuenta el Hub. Por eso el margen se mantiene al
cambiar la escala. Cada widget conserva también su centro como fracción: una generación
anterior de Cortetsu lee eso e ignora el ancla.

## Por comando

`cortetsu shell ipc scenes list | preview ID | confirm | cancel | undo | result`

`confirm` y `undo` contestan `true` al empezar. `result` dice cómo acabó: `pending`, `ok`,
`failed MOTIVO` o `none`.

## Código y pruebas

| Pieza | Archivo |
| --- | --- |
| Modelo puro | `cortetsu/modules/desktop/SceneModel.js` |
| Islas del Hub válidas, para escenas y preferencias | `cortetsu/modules/HubLayout.js` |
| Qué vale un archivo y su escritura protegida | `cortetsu/services/StoredFile.js`, `GuardedFile.qml` |
| Biblioteca, prueba y deshacer | `cortetsu/services/DesktopScenes.qml` |
| Sección y mapa | `cortetsu/modules/settings/sections/ScenesSection.qml`, `SceneMap.qml` |
| Modelo | `cortetsu/tests/test-scene-model.node.js` |
| Recuperación tras uno o dos cortes, y biblioteca en solo lectura | `scripts/features/test-scene-recovery-runtime.py` |
| Servicios reales, corte en cada paso, disco lleno y biblioteca cambiada desde fuera | `scripts/features/test-cortetsu-scenes-runtime.py` |
| Escritura que no pisa cambios ajenos, copia privada y original intacto | `scripts/features/test-guarded-file-runtime.py` |
| Monitor que se va y vuelve, y diez cambios seguidos | `scripts/features/test-scenes-nested.py` |

Volver atrás: «Deshacer» o borrar la escena. Instalar una generación anterior deja
`scenes.json` sin leer y los widgets donde estén.

## Fondos de una escena

Una escena puede traer una lista de fondos (toda la carpeta, una subcarpeta o una etiqueta).
Al aplicarla, la rotación pasa a esa lista; al deshacerla vuelve la anterior si no la has
cambiado. Sin «Cambiar el fondo solo» no hace nada, y Ajustes lo dice. La lista queda en
este equipo y no viaja al exportar.
