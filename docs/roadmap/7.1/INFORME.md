# Informe final de Cortetsu 7.1

Cierre de la misión abierta el 2026-12-31 con el plan maestro de Dilan (fases F00 a
F13, 69 tareas). La candidata está en la rama local `cortetsu-7.1`, sin publicar y sin
instalar. El equipo sigue con [7.0](../7.0/README.md).

> **Después de este informe.** Dilan autorizó publicarla e instalarla el mismo día. La
> CI encontró cuatro fallos que aquí no se habían visto: el formato de un archivo Rust,
> una prueba que confundía `apply` con `applyWaiting` y dos que quitaban permisos sin
> contar con que la CI corre como root. Ninguno era del programa. Con eso corregido dio
> 5 de 5 sobre `711c16ef`, que es lo instalado (`20261231-212919-698180`). Lo de abajo
> describe la candidata antes de publicarse.

## 1. Resumen

Las 69 tareas tienen cierre: 56 `DONE` y 13 `DONE_WITH_CONCERNS`. Están corregidos los
hallazgos R1, R2 y R4 a R7 y los ocho N; R3 resultó no ser un fallo.

- **Nada se pierde en silencio.** Escenas, reglas, portapapeles y preferencias aguantan
  archivos dañados, cortes a medias y la vuelta a una versión anterior.
- **Arranca antes.** La barra sale un 19 % antes que en 7.0 y los primeros 5 segundos
  gastan un 18 % menos de CPU, medidos en el mismo rato. Recupera lo que 7.0 perdió.
- **El teclado no se pierde** al borrar filas ni al cerrar ventanas, y el texto de
  peligro se lee en los 16 temas.

Las reservas: falta verlo con hardware real (sección 12), no hay CI remota porque no se
ha hecho push, y cuatro metas absolutas de rendimiento quedan sin certificar (sección 7).

## 2. Cumplimiento por fase

| Fase | Qué cambia para quien lo usa | Estado | Commit principal |
| --- | --- | --- | --- |
| F00 Referencia | El banco ya no cuenta como cero lo que no pudo leer, ni mezcla tamaños de historial | `DONE` | `f631a8f7` |
| F01 Datos | Una biblioteca de escenas o reglas dañada no se pisa: se relee, se copia o se recupera | `DONE` | `9ea46075` |
| F02 Portapapeles | Copiar, borrar, fijar y caducar se turnan; se dice qué se vigila | `DONE_WITH_CONCERNS`: falta H5 | `359536f8` |
| F03 Red | El total de tráfico no se inventa mientras una interfaz no se conoce | `DONE` | `62d90fbc` |
| F04 Escenas | Una escena está hecha cuando está en el disco, y siempre queda el paso para volver | `DONE_WITH_CONCERNS`: falta H2 | `f9f81540` |
| F05 Contextos y reglas | Un contexto se comprueba antes de mover nada y se deshace también tras reiniciar | `DONE` | `f9f81540` |
| F06 Volver atrás | Regresar de una versión anterior devuelve los ajustes que ella no conocía | `DONE` | `0af7b585` |
| F07 Arranque y memoria | Lo que se abre se lee al abrirlo | `DONE_WITH_CONCERNS`: arranque mejorado; cuatro metas absolutas sin certificar | `74ea2b6e` |
| F08 Privacidad y sueño | Con la sesión bloqueada no sale ni entra nada privado | `DONE_WITH_CONCERNS`: faltan H1 y H4 | `3ef97198` |
| F09 Diseño y teclado | El peligro se lee en los 16 temas y el teclado no se pierde al borrar una fila | `DONE_WITH_CONCERNS`: sin captura sobre un vídeo real | `c2e9802b` |
| F10 Encontrar y retomar | «Más» en un Hub estrecho; Intro no abre lo que ocupa el sitio de otra cosa | `DONE` | `81442acd` |
| F11 Hardware, audio y fondos | Elegir un fondo a mano gana a lo que estaba en camino | `DONE_WITH_CONCERNS`: faltan H3, H6, H7, H8 y H9 | `c5369fdc` |
| F12 Decisiones | Cada tecnología descartada tiene su dato y su condición para reabrirla | `DONE` | [DECISIONES.md](DECISIONES.md) |
| F13 Entrega | Comprobaciones sobre un solo corte, banco y este informe | `DONE_WITH_CONCERNS`: sin CI remota | `3bf37f40` |

## 3. Las 69 tareas

| Tarea | Fase | 7.0 | 7.1 | Qué hay ahora | Prueba | Commit |
| --- | --- | --- | --- | --- | --- | --- |
| P00.01 Inventario de ejecución | F00 | Parcial | `DONE` | Cada serie guarda equipo, versiones, energía y huella del instrumento, y no se comparan si difieren | `test-bench-instrument.py` | `f631a8f7` |
| P00.02 Mapa de responsabilidades | F00 | Cubierta | `DONE` | Se conserva. Los escritores nuevos (intención de escena, copia privada) releen antes de dar algo por hecho | `test-guarded-file-runtime.py` | `9ea46075` |
| P00.03 Banco mínimo | F00 | Parcial | `DONE` | Cada tamaño de avisos se reconstruye; lo no leído no cuenta como cero | `test-bench-instrument.py` | `f631a8f7` |
| P00.04 Ensayo de vuelta | F06 | Parcial | `DONE` | El ensayo edita con la versión anterior y compara clave a clave al volver | `rehearse-rollback.py` | `0af7b585` |
| P01.01 Sustituir la reutilización global | F08 | Cubierta | `DONE` | Se conserva: cada petición pregunta | `share_picker.rs` | — |
| P01.02 Selector y cancelación | F08 | Parcial | `DONE_WITH_CONCERNS` | «Recordar» dice que lo guarda el portal; una fuente retirada no se puede elegir. Falta verlo en un navegador (H4) | `test-cortetsu-screenshare-runtime.py`, `share_picker.rs` | `45d29311` |
| P01.03 Revalidar el umbral | F08 | Cubierta | `DONE` | C01 a C08 en el simulador; la respuesta tardía de un UPower que se fue no duerme el equipo | `BatteryMonitorFixture.qml`, `test-battery-live-read-runtime.py` | `3ef97198` |
| P01.04 Confirmar el sueño | F08 | Cubierta | `DONE_WITH_CONCERNS` | Una petición por ciclo, sin otra si no hay respuesta. El sueño real no se ha provocado (H1) | `SessionSleepFixture.qml`, `test-cortetsu-session-runtime.py` | — |
| P01.05 Resguardar contenido privado | F08 | Parcial | `DONE` | Con la sesión bloqueada y la red caída: ni peticiones, ni letra, ni texto de avisos | `test-lock-private-nested.py` | `3ef97198` |
| P02.01 Gaming con divergencia | F11 | Cubierta | `DONE_WITH_CONCERNS` | Se conserva: una clave cambiada fuera se dice y se respeta. Falta un juego de Steam (H6) | `test-gamemode-helper.py`, `test-gamemode-runtime.py` | — |
| P02.02 Tráfico por interfaz | F03 | Parcial | `DONE` | Base por época; contador que baja, reloj quieto, fila corta y pausa larga reinician la tasa | `test-net-traffic.node.js` | `62d90fbc` |
| P02.03 Rutas físicas y VPN | F03 | Parcial | `DONE` | Sin total mientras una interfaz no se conoce; al clasificarla vuelve sin inventar el tramo dudoso | `test-net-traffic.node.js`, `test-network-usage-runtime.py` | `62d90fbc` |
| P02.04 Red y Bluetooth | F03 | Parcial | `DONE` | Una respuesta de antes de reiniciar el servicio se descarta | `test-connectivity-wifi-runtime.py`, `test-connectivity-bluetooth-runtime.py` | `62d90fbc` |
| P02.05 Sesión del compositor | F03 | Parcial | `DONE` | Tras una ráfaga de reconexiones queda un solo observador | `test-cortetsu-hypr-stream-check-runtime.py` | `62d90fbc` |
| P03.01 Lecturas tipadas | F05 | Cubierta | `DONE` | Se conserva | `test-reading-contract.node.js` | — |
| P03.02 Operaciones largas | F05 | Parcial | `DONE` | Una operación termina una vez aunque el acuse y el final lleguen al revés | `test-reading-contract.node.js`, `test-cortetsu-contexts-runtime.py` | `f9f81540` |
| P03.03 Presión de solicitudes | F07 | Parcial | `DONE` | Tres consumidores, una sonda; de veinte búsquedas responde la última | `test-cortetsu-requests-cancel-runtime.py`, `test-cortetsu-telemetry-cost-runtime.py` | — |
| P03.04 Migración de datos | F01 | Parcial | `DONE` | Escenas y reglas dudosas no se pisan: se pueden releer, copiar o recuperar | `test-guarded-file-runtime.py`, `test-cortetsu-rules-runtime.py`, `test-cortetsu-scenes-runtime.py` | `9ea46075` |
| P03.05 Decisión arquitectónica | F05 | Cubierta | `DONE` | Se conserva el ADR-012 sin otro coordinador | `test-reading-contract.node.js` | — |
| P04.01 Censo de trabajo | F07 | Parcial | `DONE` | El censo dice de quién es cada reloj y cuándo para | `work-census.py` | `4d98be58` |
| P04.02 Suscripciones por demanda | F07 | Parcial | `DONE` | Cien aperturas y una pantalla retirada: ninguna sonda de más | `test-surface-cycles-nested.py` | `4d98be58` |
| P04.03 Memoria e imágenes | F07 | Parcial | `DONE` | Imágenes 4K, rotas y denegadas: tres recorridos sin memoria de más | `test-surface-cycles-nested.py`, `test-cortetsu-image-decoding.py` | `4d98be58` |
| P04.04 Diagnóstico de Cortetsu | F07 | Cubierta | `DONE` | Se conserva | `test-cortetsu-telemetry-cost-runtime.py` | — |
| P04.05 Presión y batería | F12 | Sin evidencia suficiente | `DONE` | Decidido: no actuar. La simulación oscila o llega tarde | `DECISIONES.md` | — |
| P05.01 Tokens semánticos | F09 | Parcial | `DONE` | El peligro escrito pasa de 2,7:1 a 4,9:1 o más en los 16 temas; también seleccionado, foco y deshabilitado | `test-cortetsu-glass.py` | `3ef97198` |
| P05.02 Material y profundidad | F09 | Parcial | `DONE_WITH_CONCERNS` | Contraste calculado con y sin desenfoque en 16 temas y capturas en tres. Sin captura sobre un vídeo real | `test-cortetsu-glass.py` | `3ef97198` |
| P05.03 Primitivos y estados | F09 | Parcial | `DONE` | Al desaparecer una fila, el teclado pasa a la vecina; uno ocupado lo conserva | `tst_FocusKeeper.qml`, `test-cortetsu-settings-runtime.py` | `c2e9802b` |
| P05.04 Movimiento interrumpible | F09 | Parcial | `DONE` | Diez cambios seguidos sin nada abierto; lo elegido en el launcher recibe el teclado | `test-scenes-nested.py`, `test-launcher-window-nested.py` | `b89168ec` |
| P05.05 Variantes compatibles | F09 | Parcial | `DONE` | Una variante que esta versión no conoce se conserva hasta que eliges otra | `tst_SurfaceRegistry.qml` | `81442acd` |
| P06.01 Modelo de escena | F04 | Parcial | `DONE` | Dos escenas con el mismo nombre conviven; exportar no lleva rutas ni notas | `test-scene-model.node.js` | `f9f81540` |
| P06.02 Lienzo y teclado | F09 | Parcial | `DONE` | El editor y las escenas se manejan con teclado al 125 % y al 200 % | `test-desktop-keyboard-nested.py` | `c2e9802b` |
| P06.03 Vista previa reversible | F04 | Parcial | `DONE` | Una escena está hecha cuando está en el disco; un corte o un fallo repetido conservan el paso para volver | `test-cortetsu-scenes-runtime.py` | `f9f81540` |
| P06.04 Hotplug y puertos | F04 | Por verificar | `DONE_WITH_CONCERNS` | Pantalla que se va y vuelve durante la prueba, y monitores ambiguos. Falta un HDMI real (H2) | `test-scenes-nested.py`, `test-scene-model.node.js` | `f9f81540` |
| P06.05 Biblioteca e intercambio | F04 | Parcial | `DONE` | Importar enseña qué añade, qué ajusta y qué falta antes de guardar | `test-cortetsu-scenes-runtime.py` | `f9f81540` |
| P07.01 Catálogo de acciones | F10 | Parcial | `DONE` | «Ver operación pendiente» y las cuatro búsquedas del plan, con su motivo | `test-cortetsu-launcher-mode-actions-runtime.py` | `81442acd` |
| P07.02 Resultados progresivos | F10 | Parcial | `DONE` | Si lo elegido desaparece, Intro no abre lo que ocupa su sitio | `test-cortetsu-launcher-apps-runtime.py`, `test-daily-keys-nested.py` | `81442acd` |
| P07.03 Hub y popouts | F10 | Parcial | `DONE` | «Más» guarda lo que no cabe en un Hub estrecho | `test-screen-differences-nested.py`, `test-cortetsu-hub-islands-runtime.py` | `81442acd` |
| P07.04 Tejido y Overview | F10 | Parcial | `DONE` | Una ventana que se cierra se lleva su tarjeta y soltar Alt enfoca una que existe | `tst_SwitcherLogic.qml`, `test-cortetsu-switcher-runtime.py` | `7acb92de` |
| P07.05 Reanudar un proyecto | F10 | Parcial | `DONE` | Un proyecto con tocayo se abre por su ruta; dos veces abre uno | `test-project-space-nested.py`, `test-cortetsu-launcher-projects.py` | `81442acd` |
| P08.01 Inspector de decisiones | F05 | Parcial | `DONE` | Pedido, efectivo, quién manda y desde cuándo | `test-cortetsu-contexts-runtime.py` | `f9f81540` |
| P08.02 Editor de reglas | F05 | Cubierta | `DONE` | Una regla actúa cuando está guardada | `test-cortetsu-rules-runtime.py`, `test-rule-model.node.js` | `9ea46075` |
| P08.03 Simulación sin efectos | F05 | Parcial | `DONE` | Comparar dos propuestas sin escribir, conectar ni lanzar nada | `test-cortetsu-rules-runtime.py` | `f9f81540` |
| P08.04 Activación por etapas | F05 | Parcial | `DONE` | Un contexto comprueba su escena antes de mover nada y devuelve escena y audio tras reiniciar | `test-cortetsu-contexts-runtime.py` | `f9f81540` |
| P08.05 Historial local mínimo | F05 | Cubierta | `DONE` | Se conserva: 200 entradas en memoria, y borrar vacía todo | `test-cortetsu-rules-runtime.py` | — |
| P09.01 Mapa de capacidades | F11 | Cubierta | `DONE` | Se conserva | `test-cortetsu-hardware-home-runtime.py` | — |
| P09.02 GPU híbrida y monitores | F11 | Por verificar | `DONE_WITH_CONCERNS` | La lectura pasiva no despierta la NVIDIA. Falta la serie con HDMI (H8) | `test-gpu-passive.py`, `test-nested-gpu-quiet.py` | — |
| P09.03 Salud y unidades | F11 | Por verificar | `DONE_WITH_CONCERNS` | Una unidad cambiada por otra se rechaza. Falta un USB real (H7) | `volumes.rs`, `test-cortetsu-hardware-volumes-runtime.py` | — |
| P09.04 Audio por aplicación | F11 | Por verificar | `DONE_WITH_CONCERNS` | Un nodo nuevo no hereda la orden vieja. Falta oírlo (H3) | `test-audio-routes-runtime.py` | — |
| P09.05 Partidas comparables | F11 | Por verificar | `DONE` | Solo se comparan partidas jugadas igual | `test-game-summary.py` | — |
| P10.01 Listas por escena | F11 | Parcial | `DONE` | Lista por pantalla, y elegir a mano gana a lo que estaba en camino | `test-wallpaper-lists.node.js`, `test-weather-wallpaper-runtime.py` | `c5369fdc` |
| P10.02 Pausas concurrentes | F11 | Cubierta | `DONE` | Se conserva: todas las causas a la vez, una reanudación | `test-orbital-nested-playback.py` | — |
| P10.03 Compartir renderizado | F11 | Por verificar | `DONE_WITH_CONCERNS` | Un proceso para dos salidas y una que se retira. Falta con dos pantallas y sonido (H9) | `test-orbital-nested-playback.py` | — |
| P10.04 Biblioteca y reproducción | F11 | Parcial | `DONE` | 500 fondos: vista en 72 ms y búsqueda en 10 ms; un archivo roto se dice | `bench-orbital-library.py`, `test-orbital-library-nested.py` | — |
| P10.05 Captura y grabación | F08 | Parcial | `DONE_WITH_CONCERNS` | Se conserva: grabación cortada, región y ventanas privadas. Retirar el permiso se simula cortando el grabador | `test-cortetsu-recorder-runtime.py`, `test-private-windows-nested.py` | — |
| P11.01 Centro de Integraciones | F10 | Parcial | `DONE` | Cuentas ficticias caducadas, y volver a la misma fila | `test-center-google.py`, `test-center-routes.py`, `test-integrations-disabled.py` | — |
| P11.02 Resumen de privacidad | F08 | Parcial | `DONE` | Un permiso retirado fuera se ve al releer; lo que no se puede saber dice «Sin información» | `test-privacy-runtime.py` | `3ef97198` |
| P11.03 Avisos y portapapeles | F02 | Parcial | `DONE_WITH_CONCERNS` | Copiar, borrar, fijar y caducar se turnan; se dice qué tipo de copia se vigila. Falta tras reentrar en la sesión (H5) | `contracts.rs`, `test-privacy-runtime.py`, `test-daily-keys-nested.py` | `359536f8` |
| P11.04 PhoneBox mínimo | F12 | Cubierta | `DONE` | Cero cambios | `DECISIONES.md` | — |
| P11.05 PhoneBox a medida | F12 | Diferida | `DONE` | Decidido: no se hace | `DECISIONES.md` | — |
| P12.01 Carga de QML y modelos | F12 | Diferida | `DONE` | Decidido: lectura al abrir en vez de AOT | `DECISIONES.md` | `74ea2b6e` |
| P12.02 Composición gráfica | F12 | Diferida | `DONE` | Decidido: no se adopta | `DECISIONES.md` | — |
| P12.03 Vídeo y buffers | F12 | Diferida | `DONE` | Decidido: política actual | `DECISIONES.md` | — |
| P12.04 Búsqueda y datos | F12 | Cubierta | `DONE` | Decidido: sin índice | `DECISIONES.md` | — |
| P12.05 Protocolos y sistema | F12 | Diferida | `DONE` | Decidido: descartado | `DECISIONES.md` | — |
| P13.01 Congelar alcance | F13 | Parcial | `DONE` | Alcance, exclusiones y condiciones para reabrir | `DECISIONES.md` | — |
| P13.02 Validación reproducible | F13 | Parcial | `DONE_WITH_CONCERNS` | Suites locales sobre el mismo contenido. La CI remota no se ha ejecutado: no hay push en esta misión | `INFORME.md` | — |
| P13.03 Prueba de migración y vuelta | F06 | Parcial | `DONE` | La copia privada devuelve lo que la versión anterior borra, y un modo privado sin dueño se pregunta | `rehearse-rollback.py`, `test-carry-over.node.js` | `0af7b585` |
| P13.04 Comprobación física | F13 | Por verificar | `DONE_WITH_CONCERNS` | Siete casos listos para Dilan; todos los simulables, simulados | `INFORME.md` | — |
| P13.05 Publicación documental | F13 | Cubierta | `DONE` | Páginas de cada tema, continuación y hoja de ruta al día; la candidata no figura como instalada | `check-docs.py` | — |

## 4. Hallazgos

| Hallazgo | Cierre | Prueba |
| --- | --- | --- |
| R1 Total de red falso con una interfaz sin clasificar | Corregido: sin total hasta conocerla | `test-net-traffic.node.js` |
| R2 Biblioteca dañada leída como buena | Corregido: solo lectura, copia y recuperación | `test-scene-model.node.js`, `test-rule-model.node.js` |
| R3 Operación terminada que cambia después | No era un fallo: se conserva y se prueba en los dos órdenes | `test-reading-contract.node.js` |
| R4 Éxito dicho antes de guardar | Corregido: hecho cuando está en el disco | `test-cortetsu-scenes-runtime.py` |
| R5 Contexto activado a medias | Corregido: validación previa y vuelta tras reiniciar | `test-cortetsu-contexts-runtime.py` |
| R6 Copia y barrido a la vez | Corregido con un candado para todos los que escriben de Cortetsu. Un `clipse` abierto por su cuenta no lo conoce: el barrido espera y se dice | `contracts.rs` |
| R7 Campos que se pierden al volver de versión | Corregido con la copia privada | `rehearse-rollback.py` |
| N1 Reglas con formato imposible aceptadas | Corregido; una regla actúa cuando está guardada | `test-rule-model.node.js` |
| N2 Escenas vacías confundidas con ausentes | Corregido | `test-scene-model.node.js` |
| N3 Variante retirada que se pierde | Corregido: se conserva hasta que eliges otra | `tst_SurfaceRegistry.qml` |
| N4 Una respuesta rota paraba la cola del portapapeles | Corregido: la siguiente orden sale siempre | `test-privacy-runtime.py` |
| N5 Clasificación tardía que no actualizaba el total | Corregido | `test-network-usage-runtime.py` |
| N6 Muestras ausentes contadas como cero en el banco | Corregido | `test-bench-instrument.py` |
| N7 Deshacer perdía el paso si fallaba dos veces | Corregido | `test-cortetsu-scenes-runtime.py` |
| N8 Un vigilante bastaba para decir «cubierto» | Corregido: texto e imagen por separado, y estado mixto | `contracts.rs` |

La revisión con thermos (un revisor de solo lectura, sobre el código hasta `c5369fdc`)
dio dos hallazgos importantes y tres menores. Cuatro están corregidos con prueba en
`889543ba`. El quinto sigue abierto: `CortetsuRules.qml` y `DesktopScenes.qml` repiten el
ciclo de guardado confirmado. Es de mantenimiento y no cambia lo que hace ninguno.

## 5. Arquitectura

- Panel, calendario, centro de control y cada página de Ajustes se leen al abrirlos.
  `WarmUp.qml` compila después de arrancar los de uso diario.
- `FocusKeeper.qml`: uno por página, decide a dónde va el teclado cuando su control
  desaparece o se deshabilita.
- `KeptCopy.qml` y `CarryOver.js`: la copia privada que devuelve los ajustes al regresar
  de una versión anterior.
- El ayudante `cortetsu-privacy` es el único que escribe el historial del portapapeles
  desde Cortetsu. El panel pide y espera la respuesta.
- Ninguna dependencia nueva ni servicio nuevo. Un proceso nuevo en el inventario,
  `cortetsu:compat-folder`, que solo corre si hace falta crear su carpeta.

Los motivos están en [DECISIONES.md](DECISIONES.md#arquitectura).

## 6. Diseño

| Qué | Antes | Ahora |
| --- | --- | --- |
| Texto de peligro sobre cristal | 2,7:1 en el peor tema | 4,9:1 o más en los 16 |
| Borrar una fila con el teclado | El foco se perdía | Pasa a la vecina, a la vista |
| Hub en una pantalla estrecha | Las islas se montaban | Lo que no cabe espera en «Más» |
| Editor y escenas | Partes solo con ratón | Todo con teclado, al 125 % y al 200 % |

42 capturas antes y 42 después (Ink, Washi y Kurogane, dos tamaños, siete superficies),
hechas en un realm sin datos personales. La auditoría de disposición no encontró
desbordes ni recortes. Están fuera del repositorio, en
`~/Documentos/Cortetsu-7.1/evidence/F09/`. Sobre un vídeo real no hay captura.

## 7. Rendimiento

7.0 es `309afb82` y la candidata, el contenido de `3bf37f40`. El equipo estaba en uso
durante el banco, con el perfil «equilibrado»; la referencia de 7.0 publicada se midió
en «rendimiento». Por eso las cifras de ahora son más altas en los dos lados. Lo que
vale es la comparación de A y B en el mismo rato, en bloques cortos alternados.

| Medida | 7.0 publicada | A1 | B (7.1) | A2 | Diferencia | Meta | Resultado | Confianza |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Barra visible | 785 ms | 1115 | 900 | 1106 | −209 ms (−19 %) | ≤738 | Mejora | Alta: n=20, los rangos no se tocan |
| CPU de los primeros 5 s | 1530 ms | 2079 | 1708 | 2057 | −365 ms (−18 %) | ≤1369 | Mejora | Alta: n=20, los rangos no se tocan |
| Memoria (PSS) al arrancar | 372 MiB | 354 | 339 | 354 | −15 MiB (−4 %) | ≤362 | Cumple | Media: n=20, los rangos se cruzan |
| Memoria tras Ajustes | 448 MiB | 404 | 387 | 398 | −12 MiB (−3 %) | ≤434 | Cumple | Media: n=8 |
| CPU por aviso, 1000 guardados | 40,8 ms | 61,9 | 60,2 | 64,1 | −2,4 ms (−4 %) | ≤39,3 | Sin empeorar | Media: n=6 |
| CPU por aviso, ninguno guardado | sin dato | 48,3 | 49,4 | 49,3 | +0,5 ms (+1 %) | — | Igual | Media: n=6 |
| CPU en reposo, por minuto | 30,1 ms | 43,8 | 43,2 | 42,7 | −0,1 ms | ≤30,1 | Igual | Media: n=4, A y B a la vez |
| Despertares por segundo | 2,5 | 2,6 | 2,8 | 2,6 | +0,2 | ≤2,5 | Igual | Baja: en la otra serie salió −0,2 |
| Memoria en reposo | 383 MiB | 342 | 331 | 326 | −4 MiB | ≤383 | Cumple | Baja: n=3 |
| Lanzador, primer fotograma | 8 ms | 11 | 11 | 11 | 0 | ≤7 | Igual | Alta: 30 aperturas |
| Lanzador, completo | 69 ms | 74,5 | 75 | 71,5 | +2 ms | ≤69 | Igual | Alta: 30 aperturas |

Una serie anterior, con el equipo más tranquilo (n=15), dio para la candidata 623 ms de
barra, 1237 ms de CPU y 337 MiB: dentro de las tres metas de arranque. Sus dos controles
se separaban 103 ms (789 y 686), y por eso se repitió en bloques alternados.

**Sin certificar:** las metas absolutas de aviso con mil, CPU en reposo, despertares y
lanzador. 7.0 tampoco las alcanza en las condiciones de hoy, y la candidata no queda
peor. La energía en vatios no se ha medido. La NVIDIA estuvo encendida todo el banco por
el uso normal del equipo, así que esta serie no dice nada de ella.

Otras medidas: cien aperturas de Hardware y Ajustes dejan la memoria propia del shell
en 437 MiB (441 a las 20 vueltas), sin ayudantes vivos; una biblioteca de 500 fondos se construye en 72 ms y busca
en 10 ms. Reposo por parejas: 150 s de espera y 240 s de medida, menos que los 300 y 600
de la receta del plan.

## 8. Funciones

Nuevas o ampliadas: recuperar una biblioteca dañada, ver qué trae una escena antes de
importarla, «Más» en el Hub, «Ver operación pendiente» en el lanzador, comparar dos
propuestas de reglas sin efectos y ver qué tipo de copia se vigila.

Se conservan todas las de 7.0, los ajustes y las variantes elegidas. PhoneBox no se ha
tocado: ningún archivo de Cortetsu lo nombra.

## 9. Pruebas

Todo en local, el 2026-12-31, sobre `3bf37f40`.

| Prueba | Resultado |
| --- | --- |
| `cortetsu test` | Pasa |
| `static-checks.txt` | 180 de 180 |
| `qml-runtime-checks.txt` | 90 de 90 |
| Contratos nativos (`legacy_contracts.py`) | Pasa |
| `build-regressions.sh` sobre una copia recién compilada | Pasa |
| `cortetsu realm qa` | 835 comprobaciones, 0 fallos, 220 capturas, ningún aviso sin clasificar |
| Pruebas anidadas | 33 de 33. `test-surface-cycles-nested.py` falló en la batería y pasa 4 de 4 tras corregir cómo mide la memoria |
| Escalas 1 y 1,5, y 1,25 y 2 | Pasan las tres pruebas que las admiten: `test-mixed-scale-nested.py`, `test-screen-text-nested.py` y `test-desktop-keyboard-nested.py` |
| `test-cortetsu-build.py` | Pasa: instalar, dos generaciones, vuelta e instalación fallida |
| `rehearse-rollback.py` | Pasa con `23ee020d`, `838fd682` y `13d75204` |
| CI remota | No ejecutada: no hay push |

El resto de las anidadas prepara sus propias pantallas y no admite otras escalas. Diez
se niegan a empezar. Cinco que sí empiezan fallan con 1,25 y 2 igual que en 7.0.
`test-screen-differences-nested.py`, nueva, pasa con sus pantallas y con 1 y 1,5; con
1,25 y 2 no llega a abrir «Más» con el ratón, y eso queda sin comprobar.

Al validar aparecieron tres defectos de las propias pruebas: las regresiones de build no
fijaban `QV4_GC_TIMELIMIT=0` como el shell real, la de las islas contaba según la hora y
la de los cien ciclos medía PSS, que sube cuando se cierra otro shell. Ningún límite se
ha relajado. También salió un fallo anterior a 7.1, un aviso al cerrar el shell en
`GameMode.qml` que hacía fallar la prueba de Hardware la mitad de las veces; corregido.

La revisión independiente llegó hasta `c5369fdc`. Lo posterior (los arreglos de esa
revisión, el desplazamiento de Ajustes y `GameMode.qml`) tiene pruebas, pero no lo ha
visto otro revisor.

### Bancos

| Banco | Resultado |
| --- | --- |
| B01 Reposo | Sin diferencia con 7.0. Falta atribuir la gráfica (H8) |
| B02 Lanzador escribiendo ya | Mismos tiempos que 7.0 y ninguna tecla perdida |
| B03 Lanzador sobre pantalla completa | Pasa con una ventana de prueba; falta un juego (H6) |
| B04 Cien ciclos | Sin consumidores, ayudantes ni memoria de más |
| B05 Muchos avisos | Medido con 0 y 1000; no empeora. El tiempo hasta la acción no se ha medido |
| B06 Escalas mixtas | Pasa con las dos parejas; el ratón sobre «Más» a 1,25 y 2, sin comprobar |
| B07 Bloqueo y pantalla apagada | Sin peticiones ni texto privado con la sesión bloqueada |
| B08 Vídeo por HDMI | Sin hacer: pide el monitor (H8 y H9) |
| B09 Juego y vuelta | Restauración selectiva probada en el anidado; falta un juego (H6) |
| B10 Red cambiante con túnel | Pasa con contadores simulados |
| B11 Tras actualizar Qt | Simulado: con la caché dañada el shell se recupera solo tras un reinicio (barra en 2,8 s, 3 de 3) y con ella vacía arranca a la primera (1,3 s, 3 de 3). Sin una actualización real de Qt |
| B12 Pantalla que se va con una escena | Pasa en el anidado; falta el HDMI (H2) |

### Casos dirigidos

| Casos | Prueba | Resultado |
| --- | --- | --- |
| C01 a C08 Batería y sueño | `BatteryMonitorFixture.qml`, `SessionSleepFixture.qml` | Pasan simulados; nada real provocado |
| C09 y C10 Compartir pantalla | `share_picker.rs`, `test-cortetsu-screenshare-runtime.py` | Pasan; falta el navegador (H4) |
| C11 Recarga con Modo juego | `test-gamemode-runtime.py` | Pasa |
| C12 Respuesta vieja de red | `test-connectivity-wifi-runtime.py`, `test-connectivity-bluetooth-runtime.py` | Pasan |
| C13 Audio retirado a mitad | `test-audio-routes-runtime.py` | Pasa; falta oírlo (H3) |
| C14 Archivo incompatible al reiniciar | `test-cortetsu-scenes-runtime.py`, `test-cortetsu-rules-runtime.py` | Pasan; el original queda igual |
| C15 Regla que se dispara a sí misma | `test-rule-model.node.js`, `test-cortetsu-rules-runtime.py` | Pasan; se detiene y lo explica |
| C16 Fuente remota caída con bloqueo | `test-lock-private-nested.py` | Pasa |

## 10. Tecnologías

Ninguna adoptada. AOT, CXX-Qt, sombreadores propios, vídeo por la NVIDIA, FTS5, otros
protocolos, SCX, eBPF, `io_uring` y cambios de kernel quedan fuera, con su dato y su
condición en [DECISIONES.md](DECISIONES.md). La simulación de presión y batería confirmó
no actuar: una regla cambiaba de modo 260 veces y la otra llegaba tarde.

## 11. Volver atrás

La candidata no está instalada, así que hoy no hay nada que revertir. Una vez
instalada: `cortetsu rollback`, `hyprctl reload` y `cortetsu shell restart`. El ensayo
con un HOME desechable pasa desde `23ee020d`, `838fd682` y `13d75204` y vuelta, con un
ajuste editado en la versión anterior. En el código, cada lote es un commit local
encima de `309afb82`.

## 12. Lo que solo puede comprobar Dilan

Después de instalar. Con una línea por caso basta: ID, qué esperabas y qué pasó.

| ID | Qué hacer | Está bien si |
| --- | --- | --- |
| H1 | Nada a propósito: si algún día la batería baja del 3 % sin cargador, fijarse | Sale un aviso y el equipo se duerme una sola vez |
| H2 | Aplicar una escena con el HDMI, desenchufar, enchufar y deshacer | No hay widgets repetidos y lo que cambiaste después sigue |
| H3 | Dos salidas de audio y dos aplicaciones: cambiar una | Suena por la elegida y la otra no se mueve |
| H4 | Compartir pantalla dos veces en una llamada de prueba, y cancelar | Pregunta cada vez y al cancelar no se ve nada |
| H5 | Volver a entrar en la sesión, pausar el portapapeles, copiar algo, reanudar y copiar otra cosa | Lo primero no está y lo segundo está una vez |
| H6 | Un juego de Steam a pantalla completa: abrir y cerrar el lanzador | El juego recupera el teclado y al salir vuelven los efectos |
| H7 | Un USB que no importe: expulsarlo con un archivo abierto y luego cerrado | Dice quién lo usa, y después sale el correcto |
| H8 | Si se da la ocasión: Hardware abierto con el panel interno y con HDMI | La NVIDIA no se enciende por abrirlo |
| H9 | Dos fondos animados en dos pantallas, uno con sonido | Suena uno solo y no quedan huecos al quitar una pantalla |
| H10 | Alt+Tab y Overview con dos monitores | Las miniaturas son las de cada ventana |

## 13. Repositorio

| | |
| --- | --- |
| Rama | `cortetsu-7.1`, local, sobre `309afb82`. `main` no se ha tocado |
| Código probado | `3bf37f40`. Después solo cambian documentación y la medida de una prueba |
| Publicado o instalado | Nada |
| Sin confirmar | `.codebase-memory/` y `CLAUDE.md`, que ya estaban y no son de esta misión |
| Evidencia | `~/Documentos/Cortetsu-7.1/`: banco, capturas, registros y matriz |

## 14. Dictamen

**`DONE_WITH_CONCERNS`.** Lo pedido está hecho y probado en aislado. Las reservas son las
comprobaciones H1 a H10, la CI remota, las metas absolutas sin certificar y lo cambiado
después de la revisión.

Lista para que Dilan decida publicarla. Antes de instalar hace falta la CI en verde.
