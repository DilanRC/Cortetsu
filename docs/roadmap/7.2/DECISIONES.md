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

## F06. Lecturas vivas

- **Una lectura a medias no borra lo que había.** La fila que el núcleo no dio se queda como
  antigua, sin velocidad. Al volver tampoco se calcula con el hueco: saldría un pico falso.
- **Una respuesta que llega tarde no se guarda «por si acaso».** Se descarta y se pregunta
  una vez más; dos respuestas nunca se mezclan.
- **Si la ventana elegida se cierra, el conmutador pasa a la vecina y no ejecuta nada.**

## F07. Hub en pantallas estrechas

- **Lo que se pliega se calcula, no se mide en pantalla.** Medir lo dibujado haría que
  plegar cambiara la medida que decidió plegar.
- **Nunca se pliegan** el lanzador, el escritorio en uso, «Más», la campana, lo que se está
  grabando ni la sesión. Por debajo de unos 340 px no cabe ni eso, y se dice en
  [BOTTOM-HUB.md](../../BOTTOM-HUB.md).

## F08. Lectura y movimiento

- **El cristal oscuro tiene un suelo de 0,87 de opacidad.** Es lo que aguanta el texto sobre
  un vídeo que alterna blanco y negro; menos lo hacía ilegible por momentos.
- **Un control activo y deshabilitado tiene su propio par de colores** en vez de una
  transparencia encima de otra.

## F09. Búsqueda y Centro

- **Intro vuelve a leer el plan.** Lo que se ve pudo cambiar en disco desde que se dibujó.
- **Una fila que desaparece deja Intro sin destino.** Pasar a la siguiente ejecutaría algo que
  nadie eligió.
- **Una cuenta caducada conserva el botón «Iniciar sesión».** Dice la acción; el motivo va al
  lado.

## F10. Grabación y compartir

- **No se afirma que nadie mire la pantalla.** `gpu-screen-recorder` la lee del núcleo, sin
  portal ni aviso de retirada. Cuando no se sabe, se dice.
- **Bloquear cancela lo pendiente y no lo reanuda.** Al volver se pide otra vez.

## F11. Juegos y fondos

- **El fondo fijo tapa el vídeo hasta 600 ms después de que exista su ventana.** El motor no
  avisa de su primera imagen; en el equipo tardó entre 237 y 290 ms.
- **Una búsqueda que se deja no enseña su página**, aunque su proceso ya hubiera terminado.

## F12. Rendimiento y tecnología

- **El arranque se queda como en 7.1.** Se probó a construir el lanzador y el menú de sesión
  después de la barra, cargados por ruta o declarados dentro, los dos o uno solo, y con
  esperas de 60, 300 y 1200 ms. La barra salía entre 35 y 60 ms antes y los cinco primeros
  segundos costaban entre 42 y 84 ms más de CPU, con un ruido de 25. El plan manda retirar
  un cambio que empeora dos veces por encima del ruido. Se revisa si Qt deja aplazar una
  ventana sin ese coste.
- **La traza del arranque es optativa y externa** (`qmlprofiler`). El shell no lleva código
  para medirse.

| Tarea | Decisión | Dato de 7.2 | Se revisa si |
| --- | --- | --- | --- |
| P04.05 Presión y batería | No actuar | Sin ahorro medido en el equipo | Hay vatios medidos y una regla que no oscile |
| P11.04 y P11.05 PhoneBox | Cero cambios | Ningún archivo del producto lo nombra | Dilan señala una tarea repetida |
| P12.01 AOT, CXX-Qt | No se adopta | Con la caché hecha, compilar no domina el arranque | La compilación vuelve a dominar con la caché hecha |
| P12.02 Otro backend | No se adopta | Ninguna vista pasa su presupuesto por dibujar | Una lo pasa y un prototipo baja su p95 |
| P12.03 Vídeo con la gráfica | Se queda la política | El motor sigue sin VA-API | La ofrece y se mide menos energía |
| P12.04 FTS5 | Descartado | La biblioteca sigue dentro de su presupuesto | Una biblioteca real lo pasa |
| P12.05 Protocolos, kernel, SCX, eBPF, io_uring | Descartado | Ningún recorrido los pide | Aparece uno con su medida |
