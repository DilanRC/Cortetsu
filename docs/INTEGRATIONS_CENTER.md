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
| Teclado | `SUPER + C`; otra vez, lo cierra |
| Lanzador | «Centro de Integraciones» y cada sección por su nombre |
| IPC | `qs ipc call center toggle`, `center show github` |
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
| `G` y una letra | Ir a una sección (`G I` Inicio, `G H` GitHub, `G V` Vercel, `G C` Calendario, `G T` Tareas…) | GitHub |
| `C` | Crear en la sección actual | GitHub, Google Calendar |
| `J` / `K` o flechas | Moverse por la lista | GitHub |
| `Enter` | Abrir | todas |
| `Alt + ←` / `Alt + →` | Atrás y adelante, con sección, filtros y posición | navegador |
| `R` | Actualizar | – |
| `Ctrl + Z` | Deshacer la última acción que lo admita | todas |
| `Escape` | Un nivel atrás; en la raíz, cierra | Cortetsu |

Las letras sueltas no actúan mientras se escribe en un campo.

## Reglas de comportamiento

1. **Apagada o cerrada, cero.** El QML de una sección se carga por URL al
   entrar y se destruye al salir. Con el Centro cerrado no queda ni su módulo.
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

Un verbo que escribe responde primero `data.plan` con `title`, `account`, `target`,
`steps`, `undo` (o `null`) y `token`; se ejecuta repitiendo la orden con
`--apply TOKEN`.
