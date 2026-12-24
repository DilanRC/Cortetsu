# Integraciones de Cortetsu 4.0

El registro canónico es [integraciones-registro.csv](integraciones-registro.csv). Recoge los 75 candidatos del formulario de autorización de Dilan, con fecha 2026-12-07: 30 autorizados (`AUTHORIZED`) y 45 rechazados (`REJECTED`). [integraciones-check.py](integraciones-check.py) comprueba los conteos y que no haya intersecciones. También impide que el código cite un `INT-*` que no esté autorizado. `check-docs` lo ejecuta.

## Decisiones comunes

- **Nada se activa solo:** el modelo está centralizado en `CortetsuConfig.enabledIntegrations`, una lista de IDs `INT-*`. Una instalación nueva las trae todas apagadas. Apagada significa cero: ni procesos, ni temporizadores, ni red, ni lectura de credenciales, ni módulos QML cargados, ni elementos en la interfaz salvo su interruptor.
- **Desde el 2026-12-24 la regla vale también para las nativas.** Antes, nueve funcionaban sin interruptor (Google Calendar, AUR, OSV, Arch Security, Workshop, Open-Meteo, OpenStreetMap, WARP y Tailscale). Una actualización no enciende ni apaga nada: el archivo que aún no lleva la marca `integrationsRevision` conserva esas nueve como estaban (WARP y Tailscale, solo si eran el proveedor de VPN configurado). Excepción: `cortetsu config export` e `import` (INT-PERS-04) tampoco pedían interruptor y ahora sí. No hay forma de saber si alguien usaba esos comandos, así que quedan apagados y el propio comando dice dónde activarlos. Límite: si vuelves a una generación anterior a este cambio y guardas un ajuste en ella, la marca se pierde y, al regresar, esas nueve se consideran otra vez encendidas.
- **Interruptor en la sección de origen:** cada integración se activa en la sección de Ajustes donde se usa. Por ejemplo, Noticias de Arch está en Actualizar el sistema. Apps y servicios › Integraciones las lista (`IntegrationsList.qml`), dice si cada una está activa y lleva a su interruptor. Las cinco sin página propia (Calendar, Tasks, WARP, Tailscale y Sincronización de configuraciones) tienen el interruptor ahí mismo. La lista se mantiene a mano.
- **Carga por URL:** el QML de una integración vive en `services/integrations/` o se carga con `Loader.source`. No se usa `LazyLoader`, que compila su `source` aunque esté inactivo, ni se importa esa carpeta como directorio.
- **Deuda de Tasks:** si `calendar.rs` supera las 1000 líneas o llega otro proveedor de Google, la paginación triple (`calendar_list`, `events`, `tasks`) pasará a una sola función, y el booleano `tasks` a un `Scope`. Las tareas se separarán en `tasks.rs`.
- **Helpers:** cada consulta externa de una integración es un helper en `cortetsu/bin` que devuelve JSON con `error`. Un fallo nunca se presenta como «sin datos». Cada helper se registra en `startup-components.json` como `on-demand`.
- **Sonda y parseo:** cada integración declara su propio `Process`, por simplicidad. El validador de inventario solo exige que el comando y el `qmlId` aparezcan en el archivo fuente. El contrato JSON `{<lista>, error}` se interpreta con `IntegrationProbe.js`. Las integraciones de Actualizar el sistema viven en `UpdatesIntegrations.qml`, hoy solo Noticias de Arch.

## Pruebas

| Prueba | Qué demuestra |
|---|---|
| `scripts/features/test-integrations-disabled.py [INT-…]` | Un caso por integración: apagada no lanza procesos, no abre archivos propios, no compila su QML ni aparece en la interfaz, y encendida sí (control). También los valores de una instalación nueva, los de una actualización y el apagado en caliente. Confirma que las 14 sin justificar no dejan código. Se ejecuta en CI. |
| `scripts/features/test-integrations-simulated.py dist/native [INT-…]` | Las siete sin cuenta real, con sus clientes de verdad (`gh`, `vercel`, `curl`, `cortetsu-calendar`, `cortetsu-orbital`) contra un servidor local, en un espacio de red sin salida, con un HOME propio y credenciales inventadas. Cada una pasa por éxito, sin red, sesión caducada, límite de peticiones y respuesta mal formada, según le aplique. Comprueba que el fallo se declara, que lo guardado no cambia, que ninguna credencial sale por la salida y que después se recupera. |

La base de los servidores simulados (`CORTETSU_GOOGLE_BASE`, `CORTETSU_WALLHAVEN_BASE`, `CORTETSU_WORKSHOP_BASE`) solo admite `http://127.0.0.1:PUERTO`: no sirve para mandar un token a otra máquina.

Dentro de un realm (`cortetsu realm exec -- python3 /workspace/scripts/features/test-integrations-simulated.py /workspace/dist/native`) pasan seis: Vercel no, porque su CLI está en el HOME del usuario y el realm no lo ve. La prueba lo dice como «SIN COMPROBAR»; en el equipo pasan las siete.

## Estado

`SIMULATED` significa que funciona contra un servicio simulado. No equivale a `VERIFIED`, que pide una comprobación con la cuenta o la sesión real. La tabla cuenta qué cubre la simulación; lo comprobado con las cuentas reales está debajo.

| ID | Integración | Qué se probó con simulación |
|---|---|---|
| INT-DEV-01 | GitHub | `cortetsu-github poll`: dos páginas, primer sondeo sin avisos, un aviso por elemento, solo peticiones `GET`. Los cuatro fallos dan `error` y no marcan nada como visto. |
| INT-DEV-02 | Vercel | `cortetsu-vercel poll`: lo mismo con el CLI `vercel` real. Sin red o con límite, el CLI reintenta hasta un minuto antes de rendirse. |
| INT-PROD-02 | Google Tasks | `cortetsu-calendar sync --tasks`: tarea con fecha en el calendario. Sin permiso (`scope_missing`), con la API apagada o con límite, conserva las últimas tareas y dice por qué. La sesión caducada pide un consentimiento nuevo con permisos solo de lectura. |
| INT-DEV-04 | Noticias de Arch | `cortetsu-arch-news` con el feed simulado. No tiene sesión que caduque. |
| INT-PERS-03 | Fondos según clima | Los servicios del shell con `curl` real: el cielo despejado aplica su carpeta y ningún fallo cambia el fondo. Aquí apareció un error real: una respuesta que no era JSON dejaba la petición sin liberar; corregido en `Requests.qml` y `WeatherFeed.qml`. |
| INT-PERS-04 | Sincronización de configuraciones | Exportar, importar y restaurar entre carpetas temporales. Un paquete ausente, vacío, cortado o ajeno no cambia nada. Las claves que acaban en una orden (inactividad, acciones del lanzador, VPN, terminal y reproductores) no viajan: un paquete recibido no puede ejecutar código. Apagada, `export` e `import` salen con código 4; `restore` y `backups` siguen disponibles. No usa la red. |
| INT-PERS-01 | Wallhaven | `cortetsu-orbital wallhaven browse/download`: página, miniatura y descarga, siempre SFW. Sin cuenta. Un fallo no crea la carpeta de fondos. |

### Comprobado con las cuentas reales (2026-12-24)

Dilan autorizó activarlas. Todas menos Wallhaven están encendidas en su configuración, sin avisos con el Centro cerrado. Solo se leyó: ninguna escritura salió hacia una cuenta.

| Integración | Leído de verdad | Lo que sigue solo simulado o pendiente |
|---|---|---|
| GitHub (`VERIFIED`) | 22 repositorios y 36 cosas que esperan, con la sesión de `gh` | Reintentar una ejecución y empezar una rama |
| Vercel (`VERIFIED`) | 3 proyectos y 40 despliegues, con la sesión de `vercel` | Volver a desplegar |
| Noticias de Arch (`VERIFIED`) | 5 noticias, 3 de ellas nombran algo instalado | |
| Google Calendar | 2 calendarios y sus eventos, con permiso solo de lectura | Crear, mover y borrar: piden otro permiso, que no se ha dado |
| Google Tasks (`SIMULATED`) | El permiso de lectura está concedido | Falta activar la API de Tasks en el proyecto de Google Cloud; «Activar la API» abre su página |
| AUR, Arch Security y OSV | 29 paquetes instalados, 14 actualizaciones y 21 avisos | Instalar y actualizar: abren `yay` en una terminal |
| Tailscale | 7 máquinas y el estado de la conexión | Conectar y desconectar |
| WARP | El cliente está instalado y su servicio en marcha | Falta aceptar sus condiciones, que solo puede hacer Dilan. Sin eso no hay estado que leer |
| Tiempo y mapa | Pronóstico de San José, búsqueda y teselas | |
| Fondos según clima (`SIMULATED`) | El cielo actual y las doce carpetas | El cambio de fondo: no hay ninguno asignado |
| Sincronización (`SIMULATED`) | El plan de una exportación, en simulacro | Exportar, importar y restaurar |
| Steam Workshop | El catálogo, sin cuenta | Suscribirse, con la sesión de Dilan en Steam |

### Activarlas y comprobarlas

Todas menos Wallhaven se activan en el [Centro de Integraciones](../../INTEGRATIONS_CENTER.md) (`SUPER + O`): la página de una sección apagada dice qué lee, qué escribe y tiene el botón. Si algo no coincide, apágala en sus opciones: con eso deja de hacer nada.

| Integración | Qué hace falta antes | Comprobar |
|---|---|---|
| GitHub | `gh auth status` debe mostrar tu sesión | Los repositorios son los tuyos. Con «Avisar con el Centro cerrado», el primer sondeo no avisa y una notificación nueva avisa una vez |
| Vercel | `vercel whoami` | Los proyectos y despliegues son los del panel. Con los avisos puestos, el próximo despliegue fallido avisa una vez |
| Google Calendar y Tasks | «Iniciar sesión»: Google pide solo permisos de lectura. Escribir se permite aparte | Los eventos de la semana y las listas coinciden con la web |
| Noticias de Arch, AUR, Arch Security y OSV | Nada, no llevan cuenta | Los títulos coinciden con [archlinux.org/news](https://archlinux.org/news/) y los avisos con [security.archlinux.org](https://security.archlinux.org/) |
| Tiempo, mapa y fondos según clima | Un lugar, elegido en el mapa o en Ajustes › Clima | Al cambiar el cielo cambia el fondo. Un cielo sin imágenes no toca nada |
| Sincronización de configuraciones | Nada | Exportar crea el archivo; importar enseña antes las diferencias, y «Copias» lo deshace |
| Tailscale y WARP | Su propio servicio en marcha | Activarlas no conecta nada: solo «Conectar» lo hace |
| Steam Workshop | Steam abierto con tu sesión, solo para suscribirte | «Suscribirse» abre la página del fondo en Steam |
| Wallhaven | Orbital › Descubrir › Wallhaven | Una búsqueda muestra miniaturas y una descarga aparece en la biblioteca |

## Ya cubiertas por funciones nativas

Nueve autorizadas ya las cubre el escritorio, cada una con su interruptor desde el 2026-12-24; el [registro](integraciones-registro.csv) da la fuente de cada una. Arch Security (INT-DEV-07) y OSV (INT-DEV-06) son los avisos de seguridad del actualizador nativo (`cortetsu-system-update advisories` y `cves`). Al fusionar `main` se retiró el helper opt-in `cortetsu-arch-security`, que duplicaba esos avisos.

## Autorizadas sin justificar

Estas integraciones están autorizadas, pero no aportan nada en este equipo: falta la herramienta que integrarían. No se implementan para no añadir código muerto. Cada una se reevalúa cuando su condición cambie. El motivo exacto está en el registro.

| ID | Integración | Condición para reevaluar |
|---|---|---|
| INT-DISP-01 | KDE Connect | Instalar KDE Connect |
| INT-DISP-02 | ADB / scrcpy | Instalar scrcpy |
| INT-DISP-03 | LocalSend | Instalar LocalSend |
| INT-DISP-04 | Syncthing | Instalar Syncthing |
| INT-DISP-06 | Home Assistant | Dar la URL de una instancia |
| INT-SEG-01 | Bitwarden | Instalar `rbw` o `bw` |
| INT-SEG-03 | Handy | Instalar Handy y verificar su interfaz |
