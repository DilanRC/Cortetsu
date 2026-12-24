# Auditoría de diseño y recorridos (2026-12-24)

Base: `main` en 5709c9d0. Capturas: 108 (nueve superficies, tres temas, cuatro
tamaños) hechas con `scripts/verification/capture-surfaces.sh` en realms
aislados; están en `~/.local/state/cortetsu/design/2026-12-24/antes/`, fuera del
repositorio. Los hallazgos llevan evidencia; lo que es opinión, lo dice.

## Resultado

La base visual aguanta: el linter da 0, la auditoría de layout da 0 en las 108
capturas y el 97 % del texto leído supera 4.5:1. El problema es de recorrido:
Cortetsu dice que algo falta o falla y no ofrece qué hacer, y para todo lo que
pasa fuera del equipo hay que salir al navegador.

## Hallazgos por impacto

| # | Hallazgo | Evidencia | Propuesta | Coste | Se acepta si |
| --- | --- | --- | --- | --- | --- |
| A1 | Los estados vacíos y de error no tienen salida | `CortetsuStateMessage` se usa en 35 sitios y no admite ninguna acción. Calendario dice «Hay que iniciar sesión» como texto suelto; Bluetooth apagado, sin botón de encender | Acción en el componente, y una regla del linter que la exija o pida el motivo | medio | 0 estados sin acción ni motivo en `qml-design-lint` |
| A2 | Lo que requiere atención está repartido en cinco sitios | Tarea 1: 16 pasos y 2 cambios de ventana | Inicio del Centro, con la acción al lado | alto | Tarea 1 en 3 pasos o menos, 0 ventanas |
| A3 | No hay vuelta atrás ni deshacer entre superficies | Solo deshacen el editor del escritorio y la importación de temas | Historial del Centro con sección, filtros y posición; deshacer en lo reversible | medio | Prueba que va y vuelve, y compara el estado |
| A4 | Texto por debajo de 4.5:1 | 29 de 987 palabras. Reales: ayuda de los campos 3.47–3.95 (los tres temas), fecha del Hub 2.38 en Washi y 3.91 en Kurogane, notas de Hardware 4.03–4.47 en Washi | Un token de texto de ayuda y un secundario más oscuro en Washi | bajo | `--words`: 0 salvo lo desactivado, que WCAG exime |
| A5 | Orbital vacío no explica nada | Con la biblioteca vacía: un panel azul liso y «Selecciona un fondo», cuando no hay ninguno | Estado vacío con «Elegir carpeta» y «Descubrir en Wallhaven» | bajo | Captura con la biblioteca vacía |
| A6 | Controles sin nombre accesible | 29 de los 91 archivos con `MouseArea` o `TapHandler` no declaran `Accessible.*` | Revisar los 29: usar el componente compartido, o declarar papel y nombre | medio | Regla del linter en 0 |
| A7 | «Elegido» se dibuja de cinco maneras | Relleno (chips del launcher), contorno (pestañas de Hardware), trazo (Dashboard), banda (Ajustes), azul (Orbital) | Tres papeles fijos, ver [DESIGN.md](../../DESIGN.md) | medio | Una sola forma por papel en las capturas |
| A8 | Integraciones sin casa | Interruptores en Ajustes, datos en el Dashboard, Workshop en Orbital, Calendario aparte | Centro de Integraciones | alto | Cada integración tiene una sección, y Wallhaven solo está en Orbital |
| A9 | Ajustes › Inicio deja media pantalla vacía a 1920 | Captura de los tres temas: el contenido acaba al 62 % de la altura | Opinión: no se rellena. El vacío es *ma* y el orden es correcto | – | – |
| A10 | El Calendario tapa el Hub a 1366 y a escala 1.5 | Capturas `*-1366x768-1-calendar`, `*-1_5-calendar` | Aceptado: es una superficie con velo y se cierra con Escape | – | – |

## Las diez tareas

Elegidas por el uso que se deduce del equipo (repositorios, Calendar, juegos,
paquetes), porque no hay métricas. Un paso es un clic, una combinación de teclas
o un texto completo. Se parte del escritorio con el navegador ya abierto y la
sesión iniciada, que es el caso más favorable para el recorrido actual.

Cómo se midió: los pasos web de las tareas 2 a 7 se recorrieron en las páginas
reales el 2026-12-24, sin guardar nada: cada diálogo se cerró antes de confirmar.
Los pasos de terminal, Ajustes y cambio de ventana, y la confirmación final, se
cuentan sobre la ruta y no se ejecutaron.

| # | Tarea | Recorrido actual | Pasos | Ventanas |
| --- | --- | --- | --- | --- |
| 1 | Qué requiere mi atención | navegador; GitHub, Vercel, Calendar y Tasks, cada uno con pestaña, dirección y Enter; Ajustes, «actualiz», Enter | 16 | 2 |
| 2 | Por qué falló una CI y reintentar | navegador, pestaña, dirección, Enter; repositorio, Actions, ejecución, trabajo (aquí se ve el error); reintentar, confirmar | 10 | 1 |
| 3 | Por qué falló un despliegue y repetirlo | navegador, pestaña, dirección, Enter; proyecto, Deployments, filtro Error, despliegue, Build Logs; menú, Redeploy, confirmar | 12 | 1 |
| 4 | Empezar un issue | navegador, pestaña, dirección, Enter; repositorio, Issues, issue, Create a branch, Create branch, copiar; terminal, carpeta, pegar; abrir el IDE; volver, abrir Tasks, añadir, título, enlace, guardar | 26 | 4 |
| 5 | Apuntar un evento con fecha y hora | navegador, pestaña, dirección, Enter; Crear, Evento, título, fecha, día, hora, opción, Guardar | 12 | 1 |
| 6 | Reservar estudio antes de una entrega | navegador, pestaña, dirección, Enter; buscar el hueco a ojo, clic en él, título, Guardar | 8 | 1 |
| 7 | Completar una tarea | navegador, pestaña, dirección, Enter; círculo | 5 | 1 |
| 8 | Actualizar conociendo los riesgos | Ajustes, «actualiz», Enter; desplegar los avisos; Actualizar | 5 | 1 |
| 9 | Encontrar algo sin saber dónde está | navegador; en GitHub, Vercel y Calendar: pestaña, dirección, Enter, buscador, texto, Enter. Tasks no tiene buscador | 19 | 1 |
| 10 | Copiar la IP de una máquina de Tailscale | terminal, `tailscale status`, Enter, seleccionar, copiar | 5 | 1 |

El «después», medido en el arnés con servicios simulados, está en
[INTEGRATIONS_CENTER.md](../INTEGRATIONS_CENTER.md#medida-de-las-diez-tareas).

## Investigación

Consultado el 2026-12-24. La fecha entre paréntesis es la que declara la página;
sin ella, la página no la da.

### Sistemas de diseño

| Fuente | Qué dice | Qué se toma |
| --- | --- | --- |
| [KDE HIG, estados](https://develop.kde.org/hig/status_changes/) | Todo error debe ser accionable, y el color nunca va solo | A1; icono y texto en el estado de cada sección |
| [KDE HIG, disposición](https://develop.kde.org/hig/layout_and_nav/) | La posición expresa importancia | Orden de Inicio |
| [GNOME HIG, placeholders](https://developer.gnome.org/hig/patterns/feedback/placeholders.html) (2026-06-21) | Encabezado, guía y acción | Forma del estado vacío |
| [GNOME HIG, sidebars](https://developer.gnome.org/hig/patterns/nav/sidebars.html) (2026-06-21) | Lateral para muchas vistas del mismo nivel | Menú del Centro |
| [Apple HIG, sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars) (2026-08-20) | Dos niveles como mucho; grupos con etiqueta | Seis grupos, sin tercer nivel |
| [Apple HIG, deshacer](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo) (2026-08-06) | Decir qué se va a deshacer y enseñar el resultado | A3 |
| [Apple HIG, progreso](https://developer.apple.com/design/human-interface-guidelines/progress-indicators) (2026-08-09) | Determinado si se puede; nada de «cargando» sin más | «Leyendo los despliegues…» en vez de «Cargando» |
| [Material 3 Expressive](https://design.google/library/expressive-material-design-google-research) | Tamaño y contención guían la vista; un 87 % de quienes tienen entre 18 y 24 años lo prefiere | Contención sí. Formas y rebotes, no: contradicen la identidad |
| [Fluent 2, navegación](https://fluent2.microsoft.design/components/web/react/nav/usage) | Etiquetas breves y escaneables | Nombres de una o dos palabras |
| [WCAG 2.2](https://www.w3.org/WAI/standards-guidelines/wcag/new-in-22/) (2026-12-18) | Foco no tapado (2.4.11), alternativa al arrastre (2.5.7), objetivo de 24 px (2.5.8) | Cortetsu exige 36 px; el arrastre del mapa tiene botones |

### Qt y rendimiento

- [Rendimiento de Qt Quick](https://doc.qt.io/qt-6/qtquick-performance.html): cargar tarde, destruir lo que no se usa, delegates simples, `PlainText`. De ahí sale la regla «una sección cargada a la vez».
- [Accessible](https://doc.qt.io/qt-6/qml-qtquick-accessible.html): `announce()` desde Qt 6.8. Se usa para el resultado de una acción.
- [Text](https://doc.qt.io/qt-6/qml-qtquick-text.html): `QtRendering` conviene con escalado fraccional; `NativeRendering`, a escala entera.
- [High DPI](https://doc.qt.io/qt-6/highdpi.html): probar en pasos de 25 %.

### Shells de Hyprland y Quickshell

Referencia de ideas, sin copiar código: las licencias GPL y AGPL no estorban a
un proyecto GPL-3.0, pero la procedencia de Cortetsu exige código propio.

| Proyecto | Licencia | Hace mejor | No se copia |
| --- | --- | --- | --- |
| [caelestia-dots/shell](https://github.com/caelestia-dots/shell) | GPL-3.0 | Transiciones de los cajones | Material 3 como lenguaje |
| [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) | GPL-3.0 | Búsqueda única con prefijos | Paneles con todo a la vez |
| [noctalia](https://github.com/noctalia-dev/noctalia-shell) | MIT | Ajustes con buscador | Reescritura en C++ |
| [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) | MIT | Procesos y sistema en un panel | Tarjetas iguales en rejilla |

Ninguno tiene GitHub, Vercel, tareas con escritura ni riesgo de paquetes: para el
Centro no hay modelo que seguir en este entorno, y la referencia es cada web original.

### Aplicaciones originales

| Integración | Fuente | Qué se imita |
| --- | --- | --- |
| GitHub | [atajos](https://docs.github.com/en/get-started/accessibility/keyboard-shortcuts), [reintentar](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs) | `/`, `G` y letra, pestañas del repositorio; reintentar solo lo fallido, hasta 30 días |
| Vercel | [gestionar despliegues](https://vercel.com/docs/deployments/managing-deployments) (2026-09-15) | Tarjetas de proyecto; filtros de rama, entorno y estado; confirmar al repetir |
| Google Calendar | [atajos](https://support.google.com/calendar/answer/37034), [crear](https://support.google.com/calendar/answer/36604), [permisos](https://developers.google.com/workspace/calendar/api/auth) (2026-09-03) | `C`, `D`, `W`, `A`, `T`; mini mes; calendarios con casilla |
| Google Tasks | [ayuda](https://support.google.com/tasks/answer/7675772) | Columnas por lista, círculo para completar |
| WARP | [modos](https://developers.cloudflare.com/warp-client/warp-modes/) | Interruptor grande y modo debajo |
| Open-Meteo | [API](https://open-meteo.com/en/docs) | Horas y hasta 16 días |
| OpenStreetMap | [teselas](https://operations.osmfoundation.org/policies/tiles/) (2026-12-18), [Nominatim](https://operations.osmfoundation.org/policies/nominatim/) | Atribución visible, agente identificable, caché de 7 días, sin descarga masiva; una búsqueda por segundo y nunca al escribir |
| AUR | [RPC](https://wiki.archlinux.org/title/Aurweb_RPC_interface) (2026-12-24) | Tabla con votos y popularidad; 4000 peticiones al día |
| OSV | [API](https://google.github.io/osv.dev/api/) (2026-12-22) | Consulta por lote |

## Después

Mismas capturas tras los cambios, con el Centro añadido
(`scripts/verification/capture-surfaces.sh`, tres temas, cuatro tamaños).

| Medida | Antes | Después |
| --- | --- | --- |
| Palabras por debajo de 4.5:1 (OCR, 1920×1080) | 29 de 987 | 17 de 1175 |
| De ellas, en texto que se puede usar | 19 | 2, corregidas después |
| Pasos de las diez tareas | 118 | 43 |

Las dos eran la fecha del Hub en Washi: el Hub deja ver el fondo de pantalla y el
gris bajaba a 4.1:1 sobre uno oscuro. Ahora usa el color de texto principal. De las
demás, once son el reloj atenuado bajo el velo de una superficie abierta, tres son el botón «Temporizador», deshabilitado hasta escribir un tiempo, y
una es un trozo de palabra que el OCR cortó. El detalle por tarea está en
[INTEGRATIONS_CENTER.md](../INTEGRATIONS_CENTER.md#medida-de-las-diez-tareas).

## Límites

- Las capturas usan un hogar vacío: no enseñan listas llenas con datos de Dilan.
- El OCR no lee todo el texto; 0 hallazgos no prueba que no quede ninguno.
- Nadie más ha probado los recorridos: miden pasos, no comprensión.
