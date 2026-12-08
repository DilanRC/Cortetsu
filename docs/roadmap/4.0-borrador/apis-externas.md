# Filas NUEVA_CAPACIDAD que dependen de un servicio externo

140 filas en 98 plugins. Generado desde `Cortetsu-4.0-matriz-Noctalia-r1.csv` con un filtro por palabras clave (token, OAuth, cookie, API, credencial, clave, HTTP, secreto, LLM, Claude, OpenAI, modelo, hub, nube, cuenta, login). El filtro es aproximado: alguna fila puede no necesitar red y alguna local puede faltar.

Para autorizar una, indica el plugin o el id de fila.

## 0rgl/ask-claude

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH30-ask-claude-02` | P1 | Privacidad e identidad de proceso | Canal stdin privado, permisos desde creacion, identificador de operacion/propiedad, cancelacion confirmada y scrub al salir. Incognito no debe mostrar ultimo prompt. |
| `EXH30-ask-claude-03` | P1 | Reanudar en destino verificado | Persistir directorio y proveedor real, confirmar cambio de permisos y ventana; no basar destino en multiplexer mas reciente. |

## 0rgl/localsend-plus

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-localsend-plus-01` | P0 | incoming.rs | Adopt security principles only; audit full threat model and distribution before bringing an independent daemon/network protocol into shell. |

## 3dprogramin/logonbox

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-logonbox-01` | P1 | Lectura/control de VPN via CLI y D-Bus | Separar modelo de estados y política de acciones; la API y comandos de LogonBox son específicos y no hay compatibilidad genérica demostrada. |

## 3dprogramin/mullvad

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-mullvad-04` | P1 | Redacción de cuenta y persistencia de ubicación | Aplicar minimización por defecto y consentimiento para cualquier IP/ubicación; evitar guardar información geográfica exacta y estados completos/debug sin retención documentada. |

## 3dprogramin/vscode

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-vscode-01` | P1 | Servicio único y snapshots tipados de estado / request IPC | Conservar la responsabilidad única de lectura y operaciones detrás de una API interna de Cortetsu, con snapshots inmutables y peticiones explícitas; portar a QtObject/QML y componentes Quickshell, sin trasladar el runtim |
| `EXH0043-vscode-04` | P1 | Presupuesto y cuotas para escaneo, parse y consultas Git | Mantener cuotas por tick y trabajos acotados: el plugin limita fileInfo, el parse de DB y los jobs Git concurrentes, y cambia a tick lento fuera del trabajo. Cortetsu puede aplicar el patrón en APIs asíncronas existentes |

## 8bury/mini-docker

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH34-mini-docker-03` | P1 | Formulario run y privacidad | No habilitar publicacion de puertos por defecto ni propagar secretos en estado/argv. Campos tipados, identidad de red y generacion de formulario. |

## aabidk20/yt-music

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-yt-music-01` | P0 | Cookies de sesión y extracción CDP | Cookies equivalen a credenciales. Los archivos destino y scratch no establecen explícitamente permisos privados, escritura atómica ni limpieza garantizada; el puerto CDP de localhost puede permitir control del navegador  |
| `EXH0043-yt-music-04` | P1 | Caché de sesión y URL de stream | URL de stream firmada puede ser credencial temporal; el disco la retiene hasta TTL. Varias escrituras de estado son directas sin reemplazo atómico; restringir permisos, validar esquema/host, no persistir URL firmada por  |
| `EXH0043-yt-music-05` | P1 | Miniaturas remotas | ID puede terminar en nombre de ruta de respaldo; curl permite redirecciones, no fija allowlist de hosts/esquema ni límite explícito de bytes. Usar identificador hash, HTTPS/host allowlist, tamaño/redirects/type acotados. |

## abuamar142/qr-share

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `QRW-02` | P1 | Secreto efímero y exportación explícita | El payload va en argv de qrencode, visible durante ejecución a observadores del mismo usuario; nombres fijos bajo /tmp si XDG_RUNTIME_DIR ausente. Token stale borra misma ruta y callback antiguo cambia busy antes de comp |

## ahmedhossamdev/reading-list

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-reading-list-02` | P1 | Metadatos HTTP y descarga de imágenes | Dejar desactivado por defecto o exigir consentimiento por dominio; bloquear loopback/link-local/privadas, validar redirects y tamaño/MIME antes de cada petición/descarga. |

## ahmedhossamdev/timezone-hub

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-timezone-hub-02` | P1 | Cambio de zona mediante owner del sistema | Autorización explícita, IANA validada, DBus timedated con evento y readback, separar preferencias de relojes de la zona real y transacción de lista. |

## ak4duy/umami

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH31-umami-03` | P1 | Autenticacion aislada y versionada | Identidad de endpoint, TLS, redireccion restringida, token por cuenta y cancelacion al cambiar; no almacenar password en ajustes de UI. |

## alexander/game-launcher

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `GL-03` | P1 | Descubrimiento de bibliotecas y resultados completos | scan_steam concatena rutas relativas a HOME sobre XDG_DATA_HOME; solo la raíz /Steam corresponde a esa base. Separar HOME/XDG y detectar bibliotecas adicionales con parsers de formato. El extractor JSON manual toma la si |

## alexander/mimir

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH35-mimir-03` | P1 | Ciclo de vida de solicitudes y aprobación | Owner con sesión/generación, solicitud y lote identificados, cancelación efectiva y resultados idempotentes, cola sin huecos, presupuesto de tokens/acciones, ack y timeout. Aprobación ligada a operación exacta y política |

## alexander/screen-toolkit

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-screen-toolkit-03` | P1 | Subir/compartir archivo | Debe ser una acción claramente explícita y mostrar destino/expiración; no incluir API key en argv/listado de procesos, validar endpoint y respuesta. |

## alexmnrs/github-activity

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH33-github-activity-02` | P1 | Cache por cuenta y frescura | No exponer datos de cuenta previa; identidad de host/login y generación de credencial, TTL/fecha civil, almacenamiento atómico, éxito y error separados por snapshot. |

## amancode22/global-menu

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-global-menu-02` | P1 | Mantener autenticación efímera loopback y límites estrictos | Token y bind loopback son buenos; limitar Content-Length y asegurar state/stdout. |

## andrewdems/vpn-manager

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-vpn-manager-03` | P1 | Importación, borrado y edición de perfiles | Delegar secretos y autorización a agente NM, no mailbox global ni archivo con claves sin garantías. Validación por UUID y tipo, operaciones serializadas y lectura posterior de autoconnect, persistir error y manejar cierr |

## ashmitw/wallpaper-station

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-wallpaper-station-01` | P1 | Owner central de rotación y aplicación multi-monitor | Separar selección, cola, preparación/aplicación y estado; adaptar a APIs/autoridad de fondos existentes para que no coexistan dos managers. |
| `EXH0043-wallpaper-station-03` | P1 | Wallhaven API y descarga con whitelist de hosts y sin redirecciones | La allowlist reduce riesgo de URL arbitraria/redirect host; conservar validación antes de cada request, tamaño/timeout/límites y transparencia sobre tráfico/token; API externa es opt-in. |
| `EXH0043-wallpaper-station-04` | P0 | Clave Wallhaven declarada secreta y excluida de config-set | Buena minimización: evita exponer el secreto en argumentos de proceso durante guardado; comprobar logs/telemetría y transporte en integración real. |

## ayagmar/binance

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-binance-01` | P1 | Datos públicos de mercado y watchlist sin credenciales | Separar el acceso público (sin helper ni claves) del flujo de cuenta reduce exposición y permite probar precios/listas de seguimiento independientemente. Adaptar cache, límites, freshness y estados claros. |

## ayagmar/headroom

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-headroom-02` | P1 | Credenciales leídas en solo lectura y renovación delegada | Principio correcto de dejar renovación a CLI propietario, pero leer archivos de credenciales amplía el acceso sensible; preferir secret store documentado, nunca mandar token a estado/log/UI. |
| `EXH0042-headroom-03` | P1 | Scheduler/backoff por cuenta | Estados por cuenta, generación de requests, cooldown al rate limit y descarte de respuestas antiguas previenen carreras y carga innecesaria; preservar un límite por host y pausa con UI inactiva. |

## azokyen/spotify-media

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `SPOTIFY-02` | P1 | Artwork invalidado en cada cambio | coverRevision cambia solo en HTTP; una descarga vieja puede reemplazar file://, ausencia de jugador o URL vacía. Dos nombres alternados permiten sobrescrituras por transferencias viejas. Usar ruta única por generación y  |

## bekiryildirimcode/prayer-times

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH32-prayer-times-03` | P1 | Consentimiento y tiempo civil | Preferir ciudad manual o cálculo local, nunca leer/enviar dirección implícitamente; sin HTTP claro ni log de URL sensible; convertir horarios con zona y validar calendario. |

## blackbartblues/keymap

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-keymap-01` | P1 | Visor común de combinaciones Hyprland, Niri y MangoWC | Los parsers reflejan registros reales cuando están disponibles y analizan archivos fuente para los compositores sin API; conservar atribución por ruta/segmento y mostrar warnings, incluir fallback seguro y no presentar e |

## cleboost/hotspot

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `HOT-03` | P1 | Secretos y conteo de clientes confiable | No interpolar contraseña en shell/argv o historial persistente; usar servicio de secretos y D-Bus. Vecinos ARP no equivalen a clientes activos, combinar únicamente con procedencia, errores y frescura. Parser nmcli debe r |

## cleboost/librelinkup

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH29-librelinkup-02` | P1 | Snapshot con identidad y caducidad | El coalescing es útil; añadir generación por cuenta, validación de esquema, antigüedad y estado desconocido antes de actualizar la interfaz. |

## cmoro-deusto/nan-usage

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-nan-usage-01` | P1 | Ritmo del cupo y avisos de reinicio | El cálculo de avisos de corto plazo y las notas en lenguaje claro son útiles; limitar valores API ausentes/anómalos y distinguir proyecciones de uso observado. |
| `EXH0042-nan-usage-03` | P0 | Autenticación HTTP mediante archivo de clave y paginación | Usar almacenamiento de secretos y un contrato HTTP que procese primero los códigos de estado frente a fallos genéricos de transporte; respetar Retry-After y limitar solicitudes de forma robusta. |

## coder/deepseek_usage

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `DEEPSEEK-02` | P1 | Cuenta, esquema e historia consistentes | Admisión HTTP ignorada y callbacks sin generación pueden mezclar claves/cuentas. Solo toma la primera wallet y convierte saldo inválido en cero; historial guarda hora y balance sin cuenta/moneda. Invalidar al cambiar cla |

## conqazht/share-wifi

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH34-share-wifi-02` | P1 | Control de hotspot transaccional | Preferir API NetworkManager con identidad de dispositivo/conexión, propietario único, operación autorizada, journal de cambios y recuperación verificada. No inferir propiedad por nombre de interfaz ni PID. |

## danielel/owntone-control

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH34-owntone-control-02` | P1 | Control remoto y privacidad | Un solo propietario autenticado, TLS/origen permitido, secretos fuera de config y URL, snapshots generacionales, receipt y confirmación de reemplazo de cola. |

## darulqutni-q/github-contributions-desktop

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH34-github-contributions-desktop-02` | P1 | Cache y revisión de cuenta/año | Identidad host/login/año, generaciones, snapshot atómico, frescura visible también en modo compacto y validación de datos. |

## davemhammer/opnsense

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-opnsense-03` | P1 | Acciones de servicio firewall | Start/stop/restart son operaciones privilegiadas y remotas; requerir confirmación explícita, permisos limitados y un contrato seguro de API antes de integrarlas. |

## davinci13/containers

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-containers-03` | P1 | Sondeos de red acotados | No adoptar shell prefix ni sudo recurrente. Usar API tipada de permisos mínimos, coalescing por generación/config, timeout y presupuesto por runtime, detectar alcance parcial. |

## decksters-lab/palette-creator

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `CONT-palette-creator-01` | P1 | Editor de roles semánticos con preview reversible | Complementa Color Picker y biblioteca Palettes; conservar edición por rol, reset y preview, con contraste de parejas y variantes claras/oscura separadas. Mantener tokens del escritorio. |

## dmopp/opnsense-traffic

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-opnsense-traffic-02` | P1 | Transporte y reconciliacion por identidad | Secretos en almacén seguro por endpoint, TLS verificable y destino explícito, tiempos limite y epoch que invalide snapshots y counters al cambiar origen. Reusar timestamp y rechazo de muestras sin confundir stale con 0. |

## edward/claude-operator

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-claude-operator-01` | P1 | Seguimiento ligero de sesiones Claude en una fuente única | El owner concentrado y separación de sesiones/uso/remote evita UI que sondea por separado; reducir polling y hacer adaptive backoff, con parseo robusto de rotaciones de transcript. Privacidad y retención deben ser opt-in |

## faented/opencode-monitor

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-opencode-monitor-02` | P1 | Cliente autenticado del API local | Mantener confinamiento loopback, límites de bytes y sesiones seguras; consumir endpoint únicamente bajo consentimiento explícito y nunca serializar la contraseña al estado UI. |
| `EXH0041-opencode-monitor-03` | P1 | Redacción de contenido sensible | Útil como defensa secundaria; los patrones y máximos de spans no garantizan cobertura para secretos arbitrarios. No usar para afirmar que el contenido es inocuo. |

## faminec/lyrics-carousel

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-lyrics-carousel-06` | P1 | Cache bounded y escritura transaccional | Cache local da apertura instantánea y upgrade posterior a tiempos de palabra, pero persistencia positiva carece de TTL/poda/límite visible y escribe JSON directamente; las búsquedas canceladas pueden terminar y cachear r |

## faminec/monkeytype-activity

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-monkeytype-activity-02` | P0 | Autenticación Ape Key y partición de caché mediante huella | No pasar credenciales por argumentos de shell; conservarlas en manejo de secretos. La huella particiona caché, pero su digest no criptográfico de 62 bits no protege secretos. Borrar cachés heredadas de texto claro o de o |
| `EXH0042-monkeytype-activity-03` | P1 | Consulta adaptativa, descarte de respuestas obsoletas y rate limit | Buena economía de red y protección por generación; mantener la espera absoluta 429 incluso con actualización manual y probar cambios concurrentes de cuenta. |

## fel/podcasts

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-podcasts-03` | P1 | Supervisión de reproductor y suscripciones | Unidad poseída, socket privado, ACK IPC tipado, cancelación y epochs; no barrido por substring ni reset que deje operación viva; guardar de forma atómica y acotar historial, secretos fuera de logs. |

## fel/vidi

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `CONT-vidi-02` | P1 | Snapshot coherente y lectura asíncrona | Capturar huella al inicio y comparar al terminar; reset pending ante rechazo; limitar memoria y validar modelo/rutas/URL. |

## felipeartur/ai-usagebar

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-ai-usagebar-01` | P1 | Consulta única multi-proveedor y cuentas separadas | Reutilizar un proceso de servicio y estado agregado evita un proceso por cápsula/monitor; mantener la CLI detrás de una interfaz con timeout y presupuesto de tamaño. |
| `EXH0043-ai-usagebar-03` | P1 | Redacción de datos sensibles antes de publicar errores | Aplicar redacción en frontera antes del estado compartido, con inputs acotados; las regex heurísticas no garantizan censura de secretos arbitrarios. Añadir casos adversariales de salida CLI. |

## gitgxldf1sh/proton-wireguard

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-proton-wireguard-03` | P1 | Protección y diagnóstico con consentimiento | No anunciar seguridad basándose en dummy, default o CLI stale; confirmación explícita de cambios sensibles, lectura posterior y resultado atómico por generación. DNS test opt-in, login delegado al cliente. |

## grassyloki/kwallet-secrets

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH33-kwallet-secrets-02` | P1 | Persistencia y respuesta transaccionales | Validar contrato y propiedad de cada campo, minimizar datos, reportar fallos parciales y preservar mapas no afectados. Codec con límites y casos de delimitador. |
| `EXH33-kwallet-secrets-03` | P1 | Supervisión segura y estado real | Unidad controlada con identidad, confirmación de registro/parada, serialización de configuración y errores diferenciados; logs redactados y limitados. |

## h465855hgg/cursor-effects

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH32-cursor-effects-03` | P1 | Preview de ajuste reversible | Preservar valor observado inicial y token de preview; serializar, confirmar y restaurar solo propiedad propia; mantener borrador y evitar callbacks tras cierre. |

## h465855hgg/lyrics

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-lyrics-02` | P1 | Credenciales temporales con borrado verificable | Los tokens salen del proceso Luau en archivo temporal; endurecer permisos, redirecciones y limpieza en fallos. |

## hbollon/shift

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-shift-03` | P1 | Señales de idle/bloqueo/suspensión con detección de huecos y fallback | Shift combina swayidle, logind vía gdbus o polling loginctl y detecta pausas del servicio/reloj; expone salud y permite backend external. Cortetsu ya tiene IdleMonitor/IdleMonitors y CortetsuSession con PrepareForSleep.  |

## hy4ri/github-notifications

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-github-notifications-02` | P1 | Lectura y descarte con undo y recibo | Cola en owner con IDs, generación y plazo persistente, operación ligada a snapshot y resultado real, sin mark-all global implícito ni flush al cerrar. |
| `EXH36-github-notifications-03` | P1 | Caché y estados por sesión | Invalidar al cambiar auth, distinguir parcial/fresco/error, publicar snapshot indivisible y calcular antigüedad con fechas ISO y reloj civil correctos. |

## hy4ri/herdr

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-herdr-02` | P1 | Seguimiento de proceso y ventana activa | Reusar el modelo de estado; la correlación PID/árbol y títulos es sensible a carreras, debe volver a validarse con identidad PID+starttime y acción explícita. |

## icefish/phone-connect

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-phone-connect-02` | P1 | Transferencia y comandos remotos confirmados | Validar pairing, identidad, capacidades y consentimiento en backend; argumentos tipados, receipt y resultado de transferencia; picker con ID único y cancelación. No enviar secretos en argv ni borrar borrador sin confirma |

## icefish/phone-operate

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0040-phone-operate-01` | P1 | Phone Operate | Panel/widget combina KDE Connect, ADB y scrcpy; UI y el acceso al dispositivo son valiosos como integración opcional. ADB encapsula órdenes shell con quote y serializa cola (adb.luau líneas 4-24, 74-93); aun así scrcpy s |

## jrohland/claudecode

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-claudecode-01` | P1 | Resumen unificado de uso y coste por modelo/día | La visibilidad de suscripciones y desgloses es útil, pero hay que etiquetar claramente métricas específicas del proveedor y ofrecer estados en texto, sin presentar costes estimados como cargos facturados. |
| `EXH0042-claudecode-03` | P0 | Rotación de refresh token OAuth y persistencia de credenciales | Los refresh tokens rotatorios se guardan de forma atómica y con permisos restrictivos; conservar solo esa semántica segura en un propietario dedicado de secretos, nunca en ajustes ordinarios o estado de UI. |
| `EXH0042-claudecode-04` | P0 | Invocación del helper mediante shell | El servicio compone una cadena de shell con una ruta entre comillas; pasar argumentos mediante una API de procesos o citar cada argumento de forma robusta. |

## jslandau/unified-taskbar

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-unified-taskbar-02` | P1 | Modelo reducido y validación de snapshots | Los guardas de tamaño y validación de IDs reducen parsing inseguro; volver a diseñar el decoder para eventos Hyprland y entradas de host, incluyendo límites antes de parsear. |

## lawnninja/motionpaper

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-motionpaper-04` | P1 | Estado por output, recuperación y playlists | El modelo aislado por connector, reconnect y generaciones ayuda; mapear a monitor ID de Orbital, no duplicar `assignments.json` ni `last_known.json`. |

## lfdominguez/claude-sessions

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH37-claude-sessions-01` | P1 | Centro de actividad de agentes por proveedor/cuenta | Exponer estado observado waiting/busy/idle y atención en Hub/barra; proveedor con contrato explícito de eventos y cuentas opt-in, IDs compuestos, redacción de títulos y datos mínimos. No analizar prompts automáticamente. |
| `EXH37-claude-sessions-02` | P1 | Lectura de límites y sesiones remotas | Solo integración mediante proveedor autorizado con acceso mínimo y TTL, estado desconocido y control de errores. Descartar lectura de token de Claude, su hash y endpoints internos; no credenciales en shell. |
| `EXH37-claude-sessions-04` | P1 | Foco de sesión, reanudación y terminal | Usar propietario de ventanas de Cortetsu y proveedor registrado para resolver destino en el momento de acción, argv estructurado y verificación posterior. Descartar kill directo, identidad por PID y comando de clipboard  |
| `EXH37-claude-sessions-05` | P1 | Planificador de actividad y cache compartida | Adoptar dedup y refrescos por evento con owner central, I/O acotado, coalescing, backpressure y cancelación por generación; no duplicar lectores de estado ni datos de sesión sensibles. |

## lowcache/claude-companion

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-claude-companion-01` | P1 | Integración de eventos mediante hooks locales con consentimiento | La distinción de eventos y consentimientos puede habilitar feedback claro sin polling. Retener mínimo estado, explicar cada permiso y asegurar desinstalación/restauración verificable; ninguna instalación fue ejecutada. |
| `EXH0042-claude-companion-03` | P0 | MCP shim con herramientas de preguntar/responder | Contrato de bridge de herramienta es transferible, pero debe implementar allowlist de methods, protocolo versionado, límites de bytes/tiempo, autenticación local/permisos y no actuar sobre todo el contexto de conversació |
| `EXH0042-claude-companion-04` | P0 | Instalación/parcheo no destructivo de hooks | El enfoque backup/merge y pruebas de reversibilidad es valioso para futura integración. En Cortetsu, installer requiere dry run, diff visible, atomic replace, backup validado, lock, rollback, permisos y uninstaller; nunc |

## lowcache/dropkitty

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `DK-02` | P1 | No enviar texto a prompt no confirmado | La espera finita del prompt no impide envio posterior si no se detecta preparado. No inyectar texto cuando falte confirmacion de terminal objetivo y estado listo. Evitar cmdline en mensajes/UI por posibles secretos; most |

## mahmoudomiesh/network-monitor

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `NETMON-03` | P1 | Diagnóstico de red sin éxito ficticio | Scanner conserva lista anterior al fallar, pero UI muestra error solo si lista vacía; spawn false no publica error. No valida stdoutTruncated ni diferencia sample fresh. Indicar stale con edad y error, limitar escaneo a  |

## marccvictoria/llamanager

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH31-llamanager-02` | P1 | Pregunta local con resultado explícito | Enviar solo mediante activacion confirmada, limitar respuesta y conservar identidad de modelo; no notificar consultas privadas ni permitir copiar estados de carga. |
| `EXH31-llamanager-03` | P1 | Editor y acciones destructivas por propietario | Separar crear/importar/editar/borrar modelo; raiz autorizada, IDs tipados, escritura atomica, backup, confirmacion y resultados independientes. |

## mdj2812/mihomo-control

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-mihomo-control-02` | P1 | Auth, TLS y almacenamiento de perfiles | No reutilizar el guardado directo de secretos ni TLS permisivo: servers.json serializa secreto en texto claro, HTTP es valor inicial y allow-insecure TLS está disponible. Utilizar secreto del sistema si existe, HTTPS/ver |

## mellotanica/launcher-pass

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-launcher-pass-02` | P1 | Acceso a campos y copia ligados a sesión | Delegar al gestor de secretos, no guardar entrada completa en UI ni usar claves de acción reutilizables; autorización, TTL real, invalidación y copia con política de historial. |
| `EXH38-launcher-pass-04` | P1 | Mutaciones con confirmación y generación | Separar borradores de operaciones, comprobar almacén/entrada y revisión, confirmar scope, usar API de gestor y readback, cancelar pinentry/reapertura obsoletos; límites de proceso y salida. |

## mera/localsend

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `LS-02` | P1 | Identidad de destino y politica de confianza | Alias y fingerprint anunciado no acreditan certificado. Verificar identidad del dispositivo segun protocolo, confirmar cambio de certificado, no activar auto-accept general ni downgrade a HTTP sin autorizacion. Mostrar a |
| `LS-03` | P1 | Recepcion acotada y cancelacion terminal | Prueba original con handler sintetico demuestra que tamano real distinto se acepta; cancelacion tras ultimo chunk termina done. Limites de bytes y archivos, reservar espacio, estado atomico por archivo, token de un solo  |
| `LS-05` | P1 | Ciclo de vida sin matar transferencias ajenas | Service envia quit al arrancar y salir sin comprobar operaciones; polling 1s sin guardia en vuelo, panel cachea token y olvida resultado de post. Un owner estable debe sobrevivir UI y evitar carreras de generacion/creden |

## mirei124/bangumi-progress

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-bangumi-progress-01` | P1 | OAuth local con state y secretos restringidos | El callback loopback y validación state/tiempos son patrones útiles; reimplementar almacenamiento de tokens con permisos y URLs HTTPS obligatorias. La validación actual permite HTTP para API base configurada. |

## nezerkill/honor-earbuds

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH35-honor-earbuds-02` | P1 | Protocolo fiable y sin dirección supuesta | Adapter por identidad y modelo comprobado, parser incremental con bounds, CRC y validación de respuesta; deadline y cuotas, errores diferenciados, no fallback a dispositivo fijo. |

## nightwatch75/claude-cockpit

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-claude-cockpit-01` | P1 | Lista de sesiones y estados de carpeta | La detección explícita de orphan/misplaced, no reanudable y reubicación es un buen patrón de recuperación de historial local. |
| `EXH0042-claude-cockpit-03` | P1 | Descubrimiento live con PID+starttime | El doble identificador reduce confusión ante reciclaje de PID y respuestas viejas; requiere sondeo adaptativo y límites de datos. |
| `EXH0042-claude-cockpit-04` | P0 | Operaciones borrar/reparar con confirmación | Conservar confirmación explícita e identidad validada; reducir y aislar a acciones reversibles/backup antes de borrado. |

## nightwatch75/keysmith

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH35-keysmith-01` | P1 | Generación local con seguridad por diseño | Usar biblioteca CSPRNG nativa auditada y schema validado, snapshot inmutable de parámetros, estimación conservadora de entropía y listas verificadas; acciones solo explícitas, no exponer secretos en árbol oculto. |
| `EXH35-keysmith-02` | P1 | Tratamiento de secretos y portapapeles | Owner de secretos aislado, UI enmascarada y expiración/lock, IPC stdin controlado sin FIFO de nombre predecible ni shell, ack y cancelación; excluir historial y advertir límites de borrado. |

## nightwatch75/kuma-status

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-kuma-status-02` | P1 | Colector acotado por origen | Conservar epoch, parser incremental y caps de concurrencia; validar esquema y limites, deadline y cancelacion, cache por origen/credencial, HTTPS/identidad exacta, secretos en owner; no mezclar IDs entre servidores. |

## noctalia/bitwarden

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `BW-02` | P1 | Cancelar efectos de respuestas secretas al cambiar sesión | copyItemField y autotype validan unlocked antes de HTTP, pero sus callbacks no repiten comprobación ni época antes de copiar/teclear. Contrasta con fetchItemFields del launcher que sí descarta tras lock. Cada secreto y e |

## notfinaldev/spotify

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH31-spotify-02` | P1 | Control de cuota y renovacion | Propietario de credenciales, refresh single-flight por cuenta, cooldown monotono y validacion de schema; nunca compartir token de otro cliente sin contrato. |

## omerfuyar/plugin-hub

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-plugin-hub-03` | P1 | Atajos con propietario y reconciliación | Owner de atajos único; máscara OR, normalización, detectar colisiones por dispatcher y submap, validar receipt de cambios y retirar solo los propios. No ejecutar unbind ciego en reload. |

## omerfuyar/resurrect

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-resurrect-01` | P1 | Snapshot declarativo de archivos | Allowlist, exclusiones, límites y clasificación por dispositivo sirven de base; conservar opt-in, preview de diffs, cifrado/retención y rechazo de secretos en configuración. No copiar ~/.config completo como default. |
| `EXH0042-resurrect-02` | P1 | Merge/revisión settings TOML | La fusión de tres vías y comprobación de roundtrip previenen pérdida silenciosa; evaluar schema/parser, no fusionar acciones, secretos ni configuración de hardware. |

## omertahaoztop/neuralwatt

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH34-neuralwatt-02` | P1 | Credenciales, frescura y aislamiento de cuenta | Secret store, identidad/epoch y resultados por endpoint con TTL, estado stale, plazo/reintentos y cancelación; no mostrar carbono de una cuenta anterior. |

## ooodnakov/handy

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-handy-02` | P1 | Historial privado bajo demanda | Adaptar filtro y tarjetas, no publicar transcripción/preview en estado de barra; usar API soportada de Handy, retención mínima y snapshot por cuenta/ruta. |
| `EXH36-handy-03` | P1 | Mutaciones e identidad de sesión | Owner de operaciones con destino inmutable, validación de revisión, confirmación ligada a ID, API de borrado con resultado y reconciliación; no DELETE directo de SQLite ajeno. |

## opecko/sonolith

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-sonolith-03` | P0 | Bridge daemon con token en Secret Service y socket control | Separación proceso y credenciales es patrón bueno, pero no integrar código Python de tercero. Escribir bridge Rust/QML IPC bajo principio de mínimo privilegio: validar socket/owner, json-line límites, scopes, timeouts, l |
| `EXH0042-sonolith-05` | P1 | Cambios de cola/favorito/playlist | Solo mostrar/despachar acciones que scope API haya autorizado; confirmar acciones destructivas y reflejar resultado del servidor. No asumir permisos de login. |

## pozzoo/hassio

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0040-hassio-03` | P1 | URL y token de API | Un token bearer permite acciones potentes; almacenarlo en secreto, bloquear HTTP, validar host/esquema y no incluirlo en logs/diagnósticos. |

## quantinium/competitive-programming-contest-tracker

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-competitive-programming-contest-tracker-03` | P1 | Recordatorios y favoritos con identidad | Reusar owner de alarmas; clave plataforma+ID+ocurrencia, entrega confirmada, reintento acotado, apertura explícita URL validada; conservar preferencias con revisión. |

## raycursive/github-prs

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH30-github-prs-02` | P1 | Cobertura parcial y caducidad explicitas | Snapshot con fuente, fecha, completitud; no ocultar error con lista previa ni cero parcial. |

## redxtech/super-productivity

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-super-productivity-01` | P1 | REST seguro de loopback | Aporta acciones sobre tareas, pero depende de un REST adicional no estándar y un token local. Adoptar la separación de operaciones/cliente y reimplementar la política HTTP en servicios con host local explícito, scope mín |
| `EXH0042-super-productivity-03` | P1 | Puente Node empaquetado | El paquete instala un plugin externo en Super Productivity y mantiene dependencias con su API/modelo; recuperar el contrato en servicio mantenido con schema versionado, autorización y salida controlada, sin distribuir un |
| `EXH0042-super-productivity-04` | P1 | Persistencia/cache e incertidumbre de mutaciones | Buen manejo de timeouts que no repite una mutación incierta y de caché/estado, pero el texto capturado puede sobrevivir en estado global y la escritura local del token exige endurecer permisos/rotación. |

## riversyx/noctaproton-vpn

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH39-noctaproton-vpn-02` | P1 | Operaciones de cuenta y protección serializadas | Destinos y épocas inmutables, rechazar enums inválidos y verificar cambios reales; no anunciar desconexión por intención. |

## robpidev/ai-hub

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-ai-hub-01` | P1 | Chat multimodelo de formato OpenAI compatible | La selección proveedor-modelo y streaming tienen valor, pero deben vivir tras cliente de red único con allowlist/HTTPS, límite de historial, cancelación, límite de bytes/token y tratamiento de respuesta truncada. No guar |
| `EXH0042-ai-hub-02` | P0 | Consentimiento granular para acciones modelo->herramienta | Separar propuesta, aprobación y ejecución; modo allow + blocklist de cadenas no forma sandbox. En Cortetsu usar broker de comandos tipado con confirmación por acción, timeout, cwd y salida limitada; nunca shell arbitrari |
| `EXH0042-ai-hub-06` | P1 | Exportación de diagnóstico con transcripción completa | El dump excluye las credenciales y reduce lista/modelos a metadatos, pero vuelca mensajes completos a JSON adjuntable. Exigir una pantalla de revisión/redacción y consentimiento por exportación; preferir resumen sin conv |

## rylos/syncthing

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-syncthing-02` | P1 | HTTP con identidad y recuperación | Limitar cola y plazos por request, invalidar/cancelar generación completa y medir tasas monotónicas; credenciales por endpoint de confianza, nunca inferir destino remoto de configuración local. |

## rylos/tailnet

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH35-tailnet-03` | P1 | Control VPN transaccional y mínimo privilegio | No debug prefs con secretos; API que entregue solo campos requeridos, snapshots con epoch, cola tipada y confirmación/readback para rutas/exit/SSH; no confiar en valores del mailbox. |

## rylos/usb-manager

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-usb-manager-03` | P1 | Desbloqueo delegado y diagnóstico de errores | Delegar secretos a diálogo/servicio de confianza por dispositivo; no mailbox ni keyfile gestionado por shell, usar API UDisks soportada y autorización. Explicar ocupado sin enumerar datos privados fuera de solicitud y se |

## salemsayed/codexbar-meter

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH32-codexbar-meter-02` | P1 | Caducidad, validación y error por proveedor | Distinguir stale/unknown/error por ventana, salida CLI verificada, límites y generación por credencial; evitar LIVE por éxito parcial aparente. |

## sankity/soundcore-buds

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-soundcore-buds-04` | P1 | Escrituras de dispositivo serializadas con estado optimista y recuperación | La cola de una sola ranura, valor pendiente y cooldown evitan acumular cambios rápidos de controles. La cola Cortetsu serializa escrituras genéricas por clave, no es propietaria de Bluetooth; reutilizar solo el principio |

## shangshui0302/github-kanban

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-github-kanban-05` | P1 | Polling/cache/account | Necesita backoff, identidad por cuenta, cuotas, privacidad, cancelación y escritura atómica, bajo un solo owner. |

## shangshui0302/token-monitor

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0042-token-monitor-01` | P0 | Validar Hub URL y credenciales solo loopback auto | Aislar origin, bloquear credencial en URL y no descubrir credenciales para destino remoto reduce el riesgo de exfiltración. |
| `EXH0042-token-monitor-02` | P1 | Proyección mínima de payload y reconstrucción cache | El estado/cache usa lista acotada de campos y vuelve a pasar por validadores al restaurar; patrón fuerte para datos externos. |
| `EXH0042-token-monitor-03` | P1 | Parser JSON chunked con límites de trabajo | Diseño de respuesta acotada por bytes, profundidad, nodos, tamaño fragmento y yielding; copiar solo tras pruebas adversarias equivalentes. |
| `EXH0042-token-monitor-04` | P1 | Generaciones/tickets para callbacks y endpoints separados | Evita que cambios de endpoint, test o callback antiguo reemplacen snapshots nuevos; mantiene fallo de history independiente. |

## snowballons/todoist-manager

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-todoist-manager-01` | P1 | Cliente Todoist v1, lectura de listas/proyectos/completadas y normalización de tareas | La experiencia de tareas, filtros, proyectos, etiquetas, paginación, conversiones de prioridad y confirmación de escrituras es funcionalmente útil. Portar sólo el dominio/contrato a un dueño QML/Rust de Cortetsu, con lím |
| `EXH0043-todoist-manager-04` | P1 | Serialización de comandos, high-water sequence, timeout y recuperación de outcomes | FIFO de una petición HTTP, secuencias por emisor y reconciliación GET ante respuestas perdidas reducen interleaving y writes duplicados; capturar las invariantes en el contrato de un cliente de red de Cortetsu. En partic |
| `EXH0043-todoist-manager-05` | P1 | Token privado y caché opcional para datos personales de tareas | La configuración marca el token secret y se evita cachearlo; puede tomar token desde env, archivo o setting. No hay validación de owner/permisos/symlink del token file; mkdir/chmod asíncronos no comprueban resultado, cre |

## soulmanyes/workspace-restore

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0041-workspace-restore-01` | P1 | Restaurar espacios/workspaces Hyprland | Aporta experiencia de snapshot y restauración explícita con opciones de monitor, etiquetas y progreso; el acoplamiento a hyprctl y al modelo de workspaces requiere nueva integración de backend. |
| `EXH0041-workspace-restore-02` | P1 | Serialización y reconciliación de ventanas | El inventario de ventanas, identidad de proceso, perfiles y reanudación de lanzamientos son específicos del estado Hyprland. Reimplementar usando APIs de compositor permitidas, sin copiar Python/proceso. |

## teagar/omniroute-quota

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `CONT-omniroute-quota-02` | P1 | Recolección con plazo global y resultado parcial | Acotar peticiones dentro del plazo de todo el ciclo; snapshot atómico con epoch, no descartar configuración nueva y aislar error de base por cuenta. |

## theblackdon/theme-switcher

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH39-theme-switcher-03` | P1 | Miniaturas de biblioteca con presupuesto | Cola acotada por visibilidad, deduplicación antes de encolar, cancelación, claves de contenido, escritura temporal y decodificación validada. Aprovechar paginación y placeholders. |

## tphilippot/git_companion

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH36-git_companion-02` | P1 | Snapshot por cuenta, lista y cobertura | Paginación limitada con total o aviso parcial, epoch por host/scope, error y fecha por recurso, debounce y presupuesto; no almacenar avatar o título de cuenta anterior. |

## umedbazarov/ruh-vpn

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-ruh-vpn-01` | P1 | Mantener proxy multi-protocolo solo tras adaptación | Backend integrado, pero API3 antigua y privilegios de red requieren rediseño de host, sandbox y permisos mínimos. |

## vasqs/habitica

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH38-habitica-02` | P1 | Account-scoped cache y refresco | Owner con vault, cuenta/generación inmutable por ronda, invalidación de callbacks y cache cifrada/minimizada o memoria, TTL y error vs vacío; un refresh en vuelo con deadline real. |
| `EXH38-habitica-03` | P1 | Acciones de hábito confirmadas | Identificar revisión de tarea y cuenta, validar permiso y dirección, deduplicar por receipt, distinguir timeout incierto y reconciliar antes de habilitar reenvío. |

## vinioli/currency-exchange

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `FX-02` | P1 | Finalización de las dos ramas y unidad base | pending=2 depende de ambos callbacks y se ignoran las dos admisiones HTTP: una denegación impide publicar la otra respuesta válida. La rama live sola no inserta USD=1; validar tipo de data.USD y publicar estado parcial c |

## vladikchi/nectarlink

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0043-nectarlink-01` | P1 | Proyección de teléfono local con token guardado fuera del estado UI | Buen patrón de token encapsulado, epoch invalidation y loopback-only/no-redirect; adaptar sólo para bridge oficialmente soportado y revisar controles de permisos del daemon. |

## wennington/cc-usage

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `CCUSAGE-03` | P1 | Caché ligada a credencial y comando | La frescura por fetched_at no identifica cuenta/comando. Una respuesta con month_percent pero sin título puede marcar fresca una UI no actualizada; falta single-flight/admisión. Ruta y configuración se insertan entre com |

## wy3z/opencodex-bar

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH0040-opencodex-bar-02` | P1 | Reset/cambio de cuenta | Separar mutaciones, confirmar y luego releer estado; validar nonce/ID, cuenta y snapshot fresco en servicio. |
| `EXH0040-opencodex-bar-03` | P1 | Token admin del servidor | No enviar secreto a host arbitrario; permitir loopback por defecto, limitar tamaño de respuesta, permisos del token y redirecciones. |

## yusuferdemyamali/quickask

| Id | Prioridad | Funcionalidad | Motivo |
|---|---|---|---|
| `EXH39-quickask-02` | P1 | Transporte, identidad de destino y credenciales | SSE completo con límites por mensaje/request, invalidar antes de detener, validar status y resultado, secreto ligado al endpoint y consentimiento de histórico; no fallback ni red automática. |
