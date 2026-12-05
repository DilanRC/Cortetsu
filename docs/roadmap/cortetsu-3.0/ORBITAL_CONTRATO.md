# Orbital: contrato del catálogo Rust

Estado: implementación sin verificar del catálogo y del supervisor de reproducción.

Invocación: `cortetsu-desktop-runtime cortetsu-orbital catalog [ruta-absoluta ...]`.
Las rutas opcionales son contenedores cuyos hijos inmediatos son wallpapers con
`project.json`. No se recorre el disco ni se inicia Steam o un renderizador.

Salida JSON única, schemaVersion 1:

- `entries`: entradas ordenadas por `id` (ruta canónica), deduplicadas.
- `assets`: directorios existentes `steamapps/common/wallpaper_engine/assets`.
- `errors`: objetos `{path,error}` de descubrimiento; no implican que la lista esté completa.

Cada entrada contiene `id`, `location`, `source` (`steam` o `custom`),
`workshopId` (solo carpetas Steam numéricas), `modified` (segundos Unix del
  directorio), `title`, `author`, `preview`, `type`, `properties`, `compatibility`
y `errors`. Con `project.json` legible añade `entryFile` (ruta relativa declarada)
y `packedScene` (`scene.pkg` o `gifscene.pkg` dentro del proyecto). Los campos ausentes son null, no metadatos inventados. `entrypoint`
aparece cuando se pudo leer el proyecto. Preview y entrypoint solo se exponen
si resuelven a archivos dentro del directorio del wallpaper; se rechazan rutas
absolutas, `..` y enlaces que escapen. `properties` conserva el objeto del autor,
sin ejecutarlo. No se infiere resolución a partir de nombres.

`compatibility` es `undetermined` hasta inspección por backend o `read-error`
cuando falla project.json. No se considera Web incompatible: el soporte depende
del motor concreto. El catálogo no promete que un Scene pueda reproducirse.

Descubrimiento: raíces ~/.local/share/Steam, ~/.steam/steam, ~/.steam/root y
~/.var/app/com.valvesoftware.Steam/.local/share/Steam; libraryfolders.vdf moderno
y antiguo; bibliotecas externas registradas allí. Se normalizan enlaces de las
raíces Steam y se deduplican entradas. Solo se enumeran hijos inmediatos de
steamapps/workshop/content/431960 y contenedores explícitos. VDF y JSON tienen
límite de 2 MiB, cada contenedor 20000 hijos y el catálogo 20000 entradas y
16 MiB de metadatos de entradas serializados (sin contar el sobre JSON). Los
límites se anuncian en errors. VDF no textual o no reconocido produce error,
no una búsqueda alternativa del disco. El contenido de proyectos es no confiable.

El módulo reutiliza el ejecutable Rust existente y serde_json; no añade daemon,
dependencias, copia de recursos ni licencia de motor al repositorio. No escribe
preferencias ni cambia la selección activa. Las raíces personalizadas se pasan
por argumento; su persistencia corresponde al servicio consumidor futuro.

QA posterior: compilar y ejecutar pruebas unitarias escritas (VDF moderno/antiguo,
truncamiento, paths escapados, JSON roto); añadir fixtures Flatpak, alias, disco
desmontado, permisos, límites, errores por entrada y archivo eliminado durante
lectura. No se ejecutaron pruebas/build/lint en esta misión. La lectura de
metadatos no proporciona aislamiento contra modificaciones concurrentes maliciosas
por otros procesos del mismo usuario; el futuro renderizador necesitará su propio
modelo de confianza y recuperación.

Instalación y rollback: no se instala este código durante construcción. En la
futura instalación autorizada, incluir este módulo en el binario de una generación
nueva, conservando la generación anterior. Revertir la generación restaura el
helper anterior; el catálogo no migra ni modifica datos del usuario.

## Supervisor de reproducción

Invocación: `cortetsu-orbital session`, solo como hijo de Quickshell. Requiere
`WAYLAND_DISPLAY` y `XDG_RUNTIME_DIR`. Toma un lock no bloqueante en
`$XDG_RUNTIME_DIR/cortetsu/orbital.lock`; si otro supervisor lo tiene, sale con
error. Termina con EOF en stdin, SIGTERM/SIGINT/SIGHUP o 30 s sin `heartbeat`;
al terminar mata todos sus renderizadores.

Entrada: una petición JSON por línea (máximo 64 KiB). Salida: un evento por línea.

| `op` | Campos | Efecto |
| --- | --- | --- |
| `heartbeat` | `battery`, `hold`, `locked`, `context` | Mantiene vivo el supervisor y actualiza su estado. `locked` (WlSessionLock activo) pausa todos los monitores; un campo ausente vale `false`, así que cada latido lleva el estado completo |
| `inspect` | `location`, `backend?` | Emite `inspection` con el veredicto del backend |
| `apply` | `monitor`, `selection` | Inicia la transacción de ownership de ese monitor |
| `stop` | `monitor` | Vuelve al fondo estático y desactiva restauración y rotación |
| `restore` | `monitor` | Aplica `previous[monitor]` |
| `covered`, `revealed` | `monitor`, `generation` | Acuses de `Background.qml`; se ignoran si la generación no coincide |
| `library` | `roots` | Carpetas absolutas adicionales (32 como máximo) |
| `favorite` | `location` | Alterna favorito |
| `collection` | `name`, `location` | Alterna pertenencia; una colección vacía se borra |
| `playlist` | `monitor`, `playlist` | Valida cada entrada con el backend y la guarda |
| `profile-save`, `profile-apply`, `profile-delete` | `monitor`, `name` | Perfiles por monitor |

`selection`: `location`, `backend` (`almamu-wayland`), `assets`, `fps` (1–144),
`volume` (0–100), `muted`, `scaling` (`fill|fit|stretch|default`), `gpu`
(`integrated|system`), `properties` (nombre → valor), `pauseOnBattery`,
`pauseFullscreen`, `restoreOnStart`. Los campos desconocidos se rechazan.

Eventos:

- `snapshot`: `outputs` por conector con `state`, `generation`, `pid`, `owner`,
  `reveal`, `covered`, `error {code,message}`, `pauseReason`
  (`monitor-off|locked|battery|context|resume`, por orden de prioridad), `selection` y `restarts`; además
  `preferences` y `backends [{id, available}]`. Solo se emite si cambió.
- `inspection`: `location`, `backend`, `available` y `verdict`
  (`{supported:true, capabilities}` o `{supported:false, code, message}`).
- `error`: `code` y `message` de una petición rechazada.

Contrato con QML: `reveal` indica si la cubierta debe ser transparente. QML
responde `covered` o `revealed` con la generación vigente después de dos
fotogramas presentados con ese estado. El supervisor no mata el motor saliente
antes de `covered` (o 3 s sin acuse) y no declara `active` antes de `revealed`. Si
el proceso saliente sirve a otros monitores, muere cuando el último de ellos
confirma `covered`.

Procesos compartidos (Orbital 2.2): varios monitores pueden compartir un proceso
`linux-wallpaperengine` (`--screen-root A --bg X … --screen-root B --bg Y …`) en
lugar de uno por monitor; con dos pantallas ahorra ~28 % de RSS en vídeo
([medición](../orbital-2.0/RENDIMIENTO.md#orbital-22-un-proceso-para-varias-pantallas)).

- **Clave de grupo.** Dos monitores comparten proceso solo si coinciden los
  argumentos globales del motor: `backend`, `assets`, `fps`, `gpu`,
  `pauseFullscreen` y `properties` (que son globales; con propiedades también
  debe coincidir `location`). `scaling` y `location` (sin propiedades) son por
  pantalla y no cuentan. `pauseOnBattery` no está en la clave: es una política
  del supervisor por monitor, no un argumento del motor.
- **Audio.** El motor abre un flujo de la banda sonora por pantalla y `--volume`
  es global al proceso, así que con sonido el vídeo sonaría una vez por monitor.
  El dueño del audio (`owns_audio`) arranca solo en su proceso y nunca se
  agrupa; solo comparten proceso las selecciones silenciadas (`muted`, o
  silenciadas por no ser el dueño).
- **Estado por monitor.** Cada `Output` conserva su fase, `generation`,
  cubierta/revelado, motivo de pausa y errores. Lo único compartido es el
  proceso, que cada miembro retiene con un `Arc`. `snapshot.outputs[m].pid`
  repite el mismo `pid` en los miembros.
- **Arranque.** Tras `covered` de un monitor, el supervisor espera (hasta 3 s,
  `COVER_TIMEOUT`) a los pares de su misma clave que están cubriéndose y lanza un
  único proceso con todos los que ya están cubiertos. Un par que no confirma a
  tiempo arranca después por su cuenta.
- **Reconstrucción.** Si un miembro cambia de selección, se pausa, se reanuda, se
  detiene, falla o se desconecta, el proceso ya no sirve a esa lista de
  pantallas: los demás miembros vuelven a la cubierta estática (nueva
  `generation`, fase `preparing`), el proceso viejo muere cuando el último miembro
  confirma `covered` y arranca uno nuevo con los que quedan. Lo mismo ocurre al
  revés: un monitor que llega con la clave de otro en marcha, o dos monitores con
  la misma clave en procesos distintos, se reinician juntos para compartir. Coste:
  el monitor que no pidió nada parpadea al fondo estático (documentado en
  RENDIMIENTO.md). Un miembro en `applying` espera a estar `active` para
  reiniciarse.
- **Muerte.** El proceso muere cuando no le queda ningún miembro (`Owned` sigue
  siendo su único dueño; `Drop` mata el grupo de procesos). Si el motor sale o se
  cae, cada miembro lo detecta y se reinicia con sus propios contadores de
  reinicio.
- **Detección de presentación.** Sin cambios: una capa con el `pid` del proceso en
  el monitor, namespace `linux-wallpaperengine`.

Renderizador: el shim `cortetsu-orbital renderer-child PID PROGRAMA ARGS…` es
interno. Solo ejecuta `/opt/linux-wallpaperengine/linux-wallpaperengine`,
fija `PR_SET_PDEATHSIG=SIGKILL` y comprueba que su padre sigue vivo antes de `exec`.

Pruebas escritas en `orbital_session.rs` (sin ejecutar): exclusión
volumen/silencio, orden de argumentos por pantalla, validación de propiedades
bool/slider/combo, rangos, inspección conservadora y preferencias versionadas y
estrictas. Las de `orbital_group.rs` cubren la clave, el audio, la unión de
argumentos de pantalla, el arranque conjunto y la espera de pares, la
reconstrucción al cambiar, pausar, detener, fallar o perder un miembro, la unión
de procesos separados, el fallo de arranque y que el último miembro libere el
proceso. `test-orbital-nested-playback.py` (sección *sharing*) lo comprueba con
dos salidas reales: un solo renderer, ambos de vuelta a `active` al cambiar uno,
ninguno con la sesión bloqueada, uno al desbloquear y ninguno al parar los dos.
