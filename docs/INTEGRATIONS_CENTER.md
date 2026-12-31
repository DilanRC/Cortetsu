# Centro de Integraciones

Una sola ventana para todas las integraciones, salvo Wallhaven, que vive en la
biblioteca de Orbital. Decisión de Dilan del 2026-12-24; sustituye al reparto
anterior de interruptores por Ajustes. El registro de qué está autorizado sigue
en [integraciones-registro.csv](roadmap/4.0-borrador/integraciones-registro.csv).

La prioridad es el recorrido: qué se quiere hacer, cuántos pasos cuesta y a
dónde se puede ir después. La apariencia sigue a [DESIGN.md](../DESIGN.md).

## Abrirlo

| Vía | Orden |
| --- | --- |
| Teclado | `SUPER + O`; otra vez, lo cierra (`SUPER + C` es del editor) |
| Lanzador | «Centro de Integraciones», y «Centro: GitHub» y las demás cuando están activas |
| Calendario de la barra | Un evento, «Crear un evento» en un día libre o la etiqueta de Google Tasks |
| IPC | `cortetsu shell ipc center toggle`, `cortetsu shell ipc centerPage show github` |
| CLI | `cortetsu center SECCIÓN VERBO [--json]` |

## Ventana

Menú lateral agrupado, buscador arriba y una sección cargada a la vez.

| Grupo | Secciones |
| --- | --- |
| Inicio | Lo que requiere atención |
| Trabajo | GitHub, Vercel |
| Agenda | Calendario, Tareas |
| Sistema | AUR, Seguridad (Arch Security y OSV), Noticias, Sincronización |
| Red | Tailscale, WARP |
| Ambiente | Tiempo y mapa (Open-Meteo, OpenStreetMap), Fondos según el clima, Steam Workshop |

Cada fila del menú dice su estado con icono y texto, nunca solo con color:
apagada, sin sesión, lista, con avisos o con error.

### Teclado

| Tecla | Acción | De dónde viene |
| --- | --- | --- |
| `/` o `Ctrl + K` | Buscar en todo | GitHub, Google Calendar |
| `G` y una letra | Ir a una sección (`G I` Inicio, `G H` GitHub, `G V` Vercel, `G C` Calendario, `G T` Tareas…) o a las actualizaciones con su riesgo (`G U`) | GitHub |
| `Espacio` | El botón de la fila: reintentar, completar, reservar tiempo, copiar la IP | – |
| `C` | Crear en la sección actual | GitHub, Google Calendar |
| `J` / `K` o flechas | Moverse por la lista | GitHub |
| `Enter` | Abrir | todas |
| `Alt + ←` / `Alt + →` | Atrás y adelante, con sección, filtros y posición | navegador |
| `R` | Actualizar | – |
| `Ctrl + Z` | Deshacer la última acción que lo admita | todas |
| `Escape` | Un nivel atrás; en la raíz, cierra | Cortetsu |

Las letras sueltas no actúan mientras se escribe en un campo.

`Tab` recorre todo lo que se puede usar y entra en una lista, en el calendario o en el
mapa por el principio. `test-center-window.py` lo comprueba en cada sección, y en cada
captura que ningún texto se corte ni pise a otro, también con el texto al 125 %.

## Reglas de comportamiento

1. **Apagada o cerrada, cero.** El QML de una sección se carga por URL al
   entrar y se destruye al salir. Con el Centro cerrado no queda ni su módulo.
   Hay una excepción: lo que ya aceptaste termina antes de que la ventana se
   destruya, y el resultado llega como aviso del shell. Un plan sin aceptar se
   descarta al cerrar.
   Solo siguen los avisos que Dilan active (sondeos de GitHub y Vercel).
2. **Ninguna pantalla sin salida.** Todo estado vacío o de error dice qué pasó
   y ofrece el siguiente paso con un botón. Lo exige el linter de diseño.
3. **Nada se escribe sin verlo antes.** Una acción que escribe, publica,
   despliega o borra tiene dos tiempos: *plan*, que no cambia nada y dice cuenta,
   destino y pasos, y *aplicar*, que solo acepta la huella de ese plan. Si
   entretanto cambió algo, la huella no vale y se enseña el plan nuevo.
4. **Respuesta, progreso y resultado** en el mismo sitio donde se pulsó. Lo
   que se puede deshacer ofrece «Deshacer»; lo que no, lo dice en el plan.
5. **Volver no pierde nada:** el historial guarda sección, filtros, elemento
   elegido y posición de la lista.
6. **Datos honestos:** cada vista dice la hora de su lectura; sin red enseña lo
   último guardado con su hora, nunca un cero.
7. **Lo probado y lo simulado, por su nombre.** Las opciones de cada sección dicen si
   su lectura está comprobada con datos reales y si sus acciones solo se han probado en
   simulación; en ese caso lo repite el plan antes de aplicar. Sale de
   `integraciones-registro.csv`, y `test-center-proof.py` falla si dejan de coincidir o
   si una sección usa algo que el registro no autoriza. Que un producto esté autorizado
   no dice que haya una sesión: eso lo dice el estado del menú.
8. **Lo ajeno no manda.** El texto de una issue se dibuja sin imágenes ni HTML:
   abrirla no pide nada a nadie. Un paquete de sincronización no trae órdenes ni
   enciende integraciones o avisos.
9. **El correo de Google es un identificador.** Google llama a tu calendario
   principal con tu correo, así que aparece en la caché de lecturas (permiso
   0600, se borra al cerrar sesión) y como argumento de la orden mientras corre.
   Los tokens nunca: viven en el llavero.

## Mapa de conexiones

Solo hay conexiones que salen de un dato real de la fuente.

| Dato | Nace en | Clave que lo une | Va a | Acción |
| --- | --- | --- | --- | --- |
| Issue | GitHub | `repo#número` | rama local, IDE, Tareas | Empezar a trabajar |
| Repositorio | GitHub | `owner/repo` = `link.org/link.repo` de Vercel | proyecto de Vercel | Ver despliegues |
| Commit | GitHub | sha = `meta.githubCommitSha` del despliegue | despliegue y su ejecución de CI | Ver despliegue / Ver CI |
| Rama | GitHub | `head.ref` = `meta.githubCommitRef` | PR y vista previa de Vercel | Abrir vista previa |
| Ejecución fallida | Actions | id de ejecución | log, reintento, tarea | Ver el fallo, reintentar |
| Despliegue fallido | Vercel | id de despliegue | log, commit en GitHub, tarea | Ver el fallo, volver a desplegar |
| Entrega | Calendario o Tareas | fecha del elemento | hueco libre antes de esa fecha | Reservar estudio |
| Tarea con enlace | Tareas | URL en las notas | issue, ejecución o despliegue de origen | Abrir el origen |
| Paquete instalado | pacman | nombre del paquete | avisos de Arch, CVE en OSV, noticia que lo nombra, ficha del AUR | Ver el riesgo |
| CVE | Arch Security | identificador CVE | detalle en OSV | Ver detalle |
| Lugar | OpenStreetMap | latitud y longitud | pronóstico y fondo por clima | Ver el tiempo aquí |
| Evento con lugar | Calendario | texto del lugar | mapa y pronóstico a esa hora | Ver en el mapa |

Descartadas porque no hay dato que las sostenga: despliegue con evento del
calendario (no comparten clave) y suscripción del Workshop con repositorio.

## Funciones que ahorran pasos

En orden de prioridad. Las siete primeras cruzan integraciones.

| Función | Por qué | Escribe |
| --- | --- | --- |
| **Inicio con acción al lado** | Es la primera pregunta del día, y hoy exige abrir cinco sitios | no |
| **Empezar un issue**: rama `N-título`, IDE en el proyecto y tarea con enlace | Tres programas y copiar a mano el número y el título | rama local; la tarea, en Google |
| **Entrada en lenguaje natural**: «entrega de redes el viernes 23:59», «dentista mañana a las 4» | Un formulario con cinco campos para una frase | Google |
| **Entrega → bloque de estudio**: busca un hueco libre antes de la fecha | Cruzar a ojo la semana y la fecha límite | Google |
| **Log del fallo y reintento** de CI o despliegue, en la primera línea con error | El log completo pasa de mil líneas y el error suele estar en una | GitHub, Vercel |
| **Búsqueda global** en lo ya leído de todas las secciones | No hay que recordar en qué servicio estaba | no |
| **Actualizaciones con riesgo**: aviso de Arch, CVE y noticia que tocan lo que tengo instalado | Los tres datos están en tres webs y ninguna sabe qué hay instalado | no |
| Copiar la IP de una máquina con una tecla | Es casi lo único que se busca en Tailscale | no |
| Diferencias antes de importar una configuración | Importar a ciegas pisa ajustes | local, con copia |

La entrada en lenguaje natural es un analizador propio y local. No usa un modelo
ni envía el texto a ninguna parte: las integraciones de IA siguen rechazadas en
el registro. Lo que no entiende lo deja en el título y lo enseña antes de crear.

El buscador encuentra secciones, lo que cada una leyó (también máquinas de Tailscale
y actualizaciones pendientes) y acciones: «desconectar warp», «crear una tarea»,
«reintentar». Una acción enseña su plan antes de hacer nada. Buscar no usa la red ni
lanza programas, y lo de una sección apagada no sale.

«Atender ahora» solo lleva lo que aún se puede atender: un fallo de hace más de 30
días, que GitHub ya no repite, baja a «Para saber». Los fallos de un mismo commit
ocupan una fila, y no sale la notificación que repite uno ya mostrado.

En Inicio, una PR tuya en rojo lleva «Reintentar» si falló un solo workflow, puedes
escribir en el repositorio y la ejecución tiene menos de 30 días, el límite de GitHub.
En otro caso la fila abre la PR, con cada comprobación. Solo se mira en las cinco
PR en rojo más recientes.

## Medida de las diez tareas

Son quince desde Centro 2.0; el nombre se queda por los enlaces.

Medido el 2026-12-24 con `scripts/features/test-center-routes.py`, que hace cada
tarea con teclas y clics reales y los cuenta. El servicio de detrás es simulado:
mide el recorrido, no la espera de la red. Un paso es una tecla o combinación, un
clic o un texto entero, y abrir el Centro es el primero. El «antes» y cómo se
midió están en la [auditoría](design/AUDITORIA-2026-12-24.md#las-diez-tareas).

| # | Tarea | Pasos antes | Pasos ahora | Ventanas antes | Ventanas ahora |
| --- | --- | --- | --- | --- | --- |
| 1 | Qué requiere mi atención | 16 | 1 | 2 | 1 |
| 2 | Por qué falló una CI y reintentar | 10 | 3 | 1 | 1 |
| 3 | Por qué falló un despliegue y repetirlo | 12 | 4 | 1 | 1 |
| 4 | Empezar un issue | 26 | 8 | 4 | 1 |
| 5 | Apuntar un evento con fecha y hora | 12 | 5 | 1 | 1 |
| 6 | Reservar estudio antes de una entrega | 8 | 4 | 1 | 1 |
| 7 | Completar una tarea | 5 | 3 | 1 | 1 |
| 8 | Actualizar conociendo los riesgos | 5 | 4 | 1 | 1 |
| 9 | Encontrar algo sin saber dónde está | 19 | 4 | 1 | 1 |
| 10 | Copiar la IP de una máquina | 5 | 4 | 1 | 1 |
| 11 | Ver qué hay que actualizar del AUR | 4 | 3 | 1 | 1 |
| 12 | Abrir una máquina por su nombre | 7 | 4 | 1 | 1 |
| 13 | Desconectar Tailscale | 5 | 5 | 1 | 1 |
| 14 | Ir a instalar los arreglos de seguridad | 5 | 4 | 1 | 1 |
| 15 | Poner mi lugar en el tiempo | 8 | 8 | 1 | 1 |

En las diez primeras, «antes» es la web de cada servicio. En las otras cinco es el
propio Centro antes de Centro 2.0 (`89ceebbb`), recorrido con el mismo arnés.

Donde la mejora depende del caso:

- **2 y 3:** «Reintentar» y «Repetir» están en la fila de Inicio (`Espacio`), y el plan
  dice qué falló antes de confirmar. Si el registro tarda más de 6 s, el plan sale
  sin el motivo. Un despliegue bloqueado por permisos no ofrece repetirse.
- **4:** si el repositorio está clonado en una sola carpeta no se pregunta cuál: el
  plan la nombra. Con varias se elige, y son 9.
- **7:** son 3 pasos si la tarea vence hoy o ya venció, porque sale en Inicio.
  Cualquier otra cuesta 5 (`G T`, `Espacio`, `Enter`), los mismos que en la web;
  la ganancia ahí es no salir del escritorio.
- **10:** con el teclado se suma uno por cada fila hasta la máquina. Con el ratón
  son siempre 4.
- **8:** baja un solo paso. Lo que cambia es lo que se ve antes de pulsar: cada
  paquete con su aviso, su CVE y la noticia que lo nombra.

La prueba falla si una tarea pasa a costar más pasos que los de esta tabla.

## Permisos

| Servicio | Sesión | Permiso | Cuándo se pide |
| --- | --- | --- | --- |
| GitHub | la de `gh` | los que ya tiene | nunca más |
| Vercel | la de `vercel` | los que ya tiene | nunca más |
| Google, leer | OAuth propio | `calendar.events.readonly`, `calendar.calendarlist.readonly`, `tasks.readonly` | al activar |
| Google, escribir | el mismo | `calendar.events.owned` y `tasks` | al pulsar «Permitir crear y editar» |
| Tailscale, WARP | su propio servicio | ninguno | – |
| Resto | sin cuenta | – | – |

`calendar.events.owned` solo alcanza los calendarios propios; por eso se elige
en lugar de `calendar.events`.

## Contrato del helper

`cortetsu-center SECCIÓN VERBO [argumentos] [--json]`. Con `--json`:

```json
{"schema": 1, "ok": true, "fetchedAt": 1798132800, "stale": false, "data": {}, "error": null}
```

Un error lleva `{"code", "message", "next": {"label", "action"}}`; `code` es uno de
`disabled`, `missing_tool`, `auth_required`, `scope_missing`, `offline`, `rate_limited`,
`not_found`, `bad_response`, `plan_stale`, `failed`. Salida: 0 bien, 1 fallo, 2 uso
incorrecto, 4 integración apagada. Apagada, el helper sale antes de leer ninguna
credencial y de abrir ninguna conexión.

Con `--json --early` sale antes otra línea igual, con `"early": true`, si queda guardado lo
de la última visita: el Centro lo pinta mientras llega la respuesta y dice de cuándo es. No
sale lo leído antes de una escritura ni el estado de un servicio local, y si la sesión ya no
vale se borra también lo guardado.

Un verbo que escribe responde primero `data.plan` con `title`, `account`, `target`,
`steps`, `undo` (o `null`) y `token`; se ejecuta repitiendo la orden con
`--apply TOKEN`.
