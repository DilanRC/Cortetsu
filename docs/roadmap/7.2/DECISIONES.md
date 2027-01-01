# Cortetsu 7.2: decisiones

## F00. Banco

- **Dos programas.** `bench-realm-shells.py` mide y `bench-compare.py` decide. Así el que
  mide no cambia cuando cambia el criterio, y su huella sigue siendo la misma.
- **El árbol se identifica por su contenido.** HEAD no ve una edición sin confirmar ni un
  archivo nuevo, y los dos se compilan. La documentación no cuenta como entrada.
- **Las condiciones se leen de sysfs cada 5 s, desde fuera del realm.** Cuesta lo mismo a
  las dos versiones y no arranca procesos.

## F01. Portapapeles

- **Sin turno no se escribe.** Antes, pasados 3 s, la copia se guardaba igualmente para no
  perderla. Era peor: quien tenía el turno la borraba al guardar su lectura vieja, y a
  veces borraba también la suya.
- **Lo que espera vive en memoria**, hasta 64 MiB. Lo que pase de ahí se queda en la
  tubería, sin recortar. No hay cola en disco: sería un segundo historial con textos
  privados.
- **El resultado de clipse se comprueba en el historial**, no por su código de salida. La
  copia nunca se envía dos veces. Si clipse muere a mitad de escribir, vuelve el historial
  anterior.
- **El tipo viaja en una variable de entorno** y no como argumento de `store`. Una
  generación anterior no conoce ese argumento y, al volver a ella, rechazaría las copias.

## F02. Bibliotecas

- **Lo desconocido se queda en su sitio** en vez de ir a un campo aparte: se conserva solo
  al copiar el objeto, y exportar sigue usando la lista cerrada de campos admitidos.
- **Un enlace con una escena borrada no es un daño**: 7.0 los dejaba. Un número donde va
  una pantalla sí lo es, y protege el archivo.
- **Entre dos reglas con el mismo identificador gana la que no se entiende**, porque es la
  única que no se puede cambiar sin saber qué dice.

## F03. Volver de versión

- **Una pantalla que ya no está no vuelve** si tenía algún ajuste que la versión anterior
  conocía: esa versión lo habría conservado, así que alguien la quitó.
- **La copia no lleva rutas ni nombres**, sino una huella de equipo y usuario. Una copia de
  otro perfil no se mezcla sola ni se pierde.
- **Una copia que no se guardó no invalida las preferencias.** Son dos resultados y Ajustes
  los dice por separado.

## F04. Escenas

- **La decisión es una función pura** (`settleCut`) de lo que dicen los dos archivos. Por eso
  un segundo corte no necesita memoria del primero.
- **El formato de `scene-step.json` sigue en `schema: 1`** con un campo nuevo, `link`. 7.1 lo
  lee y lo ignora.
- **Si falla la biblioteca al aplicar, el escritorio vuelve; al deshacer, no.** Quien deshace
  quiere el escritorio de antes, y lo que falta es una anotación.
- **Deshacer devuelve también cuál era la escena puesta**, en vez de dejarlo en ninguna.

## F05. Contextos

- **Activar espera al disco** (`GuardedFile.flush`, alrededor de 1 ms) en vez de volverse
  asíncrono: lo que sigue depende de que la vuelta atrás esté guardada.
- **Si no se puede guardar, no se activa.** Desactivar sí se puede: devuelve ajustes y no
  necesita una vuelta atrás nueva.
- **Tras un cierre a mitad no se continúa solo.** Pueden haber pasado horas; se dice qué falta
  y se ofrece pedirlo.
- **Reglas y escenas comparten la prueba, no el código**: el motivo está en
  [ADR-012](../../architecture/adr-012-reading-contract.md).
