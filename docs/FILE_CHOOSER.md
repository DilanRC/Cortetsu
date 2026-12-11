# Selector de archivos (portal FileChooser)

Cortetsu sustituye el diálogo de `xdg-desktop-portal-gtk` por una superficie
propia. «Abrir» y «Guardar como» de Firefox, Steam, Electron y Flatpak llegan a
`xdg-desktop-portal`, que llama a un backend; el backend es `cortetsu-file-chooser`
y el diálogo es del shell.

**Estado.** Activo desde el 2026-12-05. Fases A (backend Rust, contrato con el
shell, artefactos de enrutado), B (respaldo a GTK y superficie QML) y C (enrutado
por el instalador) hechas.

- Publicado: `origin/main` en `1e3d7f4a`, con CI 5/5 en verde.
- Instalado: generación `20261205-135859-176905`, revisión `8d822996`. Los
  commits posteriores solo tocan una prueba y documentación.
- Probado: las suites de «Pruebas» y la QA física con puntero virtual del final
  de este documento. Las apps reales (Firefox, Flatpak), la escala 1,5, el
  teclado en vivo y el respaldo GTK en vivo están en el seguimiento.

## Piezas

| Archivo | Papel |
|---|---|
| `cortetsu/desktop-runtime-rs/src/file_chooser.rs` | `cortetsu-file-chooser`: backend D-Bus, validación, cola y plazos |
| `cortetsu/desktop-runtime-rs/src/file_chooser/tests.rs` | Pruebas unitarias de validación y respuesta |
| `cortetsu/desktop-runtime-rs/src/shellprompt.rs` | Puente con el shell (socket 0600 + `qs ipc`), compartido con los diálogos de contraseña |
| `cortetsu/desktop-runtime-rs/tests/file_chooser.rs` | Contrato D-Bus en un bus privado, con un shell falso, un GTK falso y `xdg-desktop-portal` real |
| `cortetsu/modules/FileChooserHost.qml` | Host en el shell: IPC `filechooser`, socket, `shown`/`done`, ventana solo mientras hay petición |
| `cortetsu/modules/filechooser/FileChooserDialog.qml` | El diálogo: lugares, lista, filtros, opciones, guardar, vista previa y estados |
| `cortetsu/modules/filechooser/FileChooserRow.qml`, `FileChooserCycle.qml`, `FileChooserLogic.js` | Fila de la lista, selector cíclico (filtro y opciones) y lógica pura (globs, MIME, nombres, tamaños) |
| `scripts/features/test-cortetsu-file-chooser-runtime.py` | El diálogo en `offscreen` con un HOME temporal |
| `scripts/features/test-cortetsu-file-chooser-e2e.py` | Helper real + host real en un bus y un shell aislados |
| `scripts/features/test-cortetsu-file-chooser-window-runtime.py` | La ventana real del diálogo en un Hyprland anidado: con un filtro el shell sigue en reposo y responde |
| `cortetsu/bin/cortetsu-file-chooser` | Punto de entrada estable (`native-helpers.tsv`) |
| `config/portal/cortetsu.portal` | Declara el backend ante `xdg-desktop-portal` |
| `config/portal/org.freedesktop.impl.portal.desktop.cortetsu.service` | Activación D-Bus del backend |
| `config/portal/hyprland-portals.conf` | Enrutado de `FileChooser` a `cortetsu` |

Los tres archivos de `config/portal/` no están en `dotfiles/manifest.toml`: el
instalador no los despliega.

## Hechos verificados

Entorno: `xdg-desktop-portal 1.22.1-2.1`, `xdg-desktop-portal-gtk 1.15.3`,
`xdg-desktop-portal-hyprland 1.5.0`, `dbus-daemon` en un bus privado
(`dbus-daemon --config-file`, solo con los servicios de la prueba) y
`/usr/lib/xdg-desktop-portal --verbose -r` con `XDG_CURRENT_DESKTOP=Hyprland`,
`HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME` y `XDG_RUNTIME_DIR` temporales. Nada
se escribió en `/usr` ni en la sesión real.

| Pregunta | Resultado |
|---|---|
| ¿Dónde busca los `.portal`? | `$XDG_DATA_HOME/xdg-desktop-portal/portals/` funciona sin root (`XDP: loading …/data/xdg-desktop-portal/portals/cortetsu.portal`). También `$XDG_DATA_DIRS/xdg-desktop-portal/portals/`. Se leen al arrancar. |
| ¿Dónde busca `hyprland-portals.conf`? | En este orden: `$XDG_CONFIG_HOME/xdg-desktop-portal/`, `/etc/xdg/xdg-desktop-portal/`, `/etc/xdg-desktop-portal/`, `$XDG_DATA_HOME/xdg-desktop-portal/`, `/usr/share/xdg-desktop-portal/`. Usa el nombre del escritorio en minúsculas y, después, `portals.conf`. |
| ¿Hay que repetir `default=hyprland;gtk`? | No. Con un archivo de usuario que solo dice `org.freedesktop.impl.portal.FileChooser=cortetsu`, el log sigue mostrando `Using hyprland.portal for …ScreenCast (default config)` y `gtk.portal for …Notification (default config)`. La configuración del sistema se fusiona. |
| ¿Se activa el backend por D-Bus? | Sí. `Activating service name='org.freedesktop.impl.portal.desktop.cortetsu' requested by … xdg-desktop-portal`. |
| Llamada completa con el portal real | `OpenFile` y `SaveFile` del frontend llegan al backend y la respuesta vuelve como `Response`: `(0, {'choices': [('enc', 'l1')], 'current_filter': ('Imágenes', …), 'uris': ['file:///…']})`. Cancelar da `(1, …)`. |
| `Request.Close` desde la app | `x-d-p` llama a `org.freedesktop.impl.portal.Request.Close` en el `handle`; el backend cierra el diálogo (el shell falso vio el socket cerrado tras 1,0 s). A la app no le llega `Response`. |
| Un cliente que termina | `gdbus call` devuelve el `handle` y sale: la petición se queda sin dueño. Para recibir el `Response` hace falta una conexión viva (el contrato usa `zbus`). El backend cierra el diálogo cuando el dueño del nombre desaparece (prueba con `gdbus` terminado). |
| `app_id` | Lo decide `x-d-p`, no el llamante. En la prueba llegó el nombre del scope de systemd del proceso que llamó. |
| El backend devuelve solo `file://` | Sí, siempre (`url::Url::from_file_path`). Sin ruta absoluta no hay URI. |

Rollback, medido con un `gtk` falso que posee su nombre en el bus privado:

| Estado de usuario | Qué pasa |
|---|---|
| Conf + `.portal` + servicio | Responde `cortetsu`. |
| Sin conf (con `.portal`) | El `default` del sistema: no se llama a `cortetsu`. |
| Conf sin `.portal` | `x-d-p` usa GTK (`uris: ['file:///from-gtk']`). |
| Conf + `.portal`, pero el servicio no existe o no arranca | Respuesta 2 a la app. **No hay respaldo a GTK**, ni escribiendo `cortetsu;gtk`. |
| Shell sin el IPC `filechooser`, o sin shell | Con el respaldo (abajo), responde GTK. Sin GTK, el backend responde 2 en menos de 4 s. |

`x-d-p` no cae a GTK si el servicio del backend no existe: de ahí que el respaldo
viva dentro del backend (arriba, solo cubre un backend que arranca y un shell
que no responde). Borrar el helper o el servicio con la conf puesta sigue
dejando sin selector hasta que se borre la conf. El instalador debe quitar la
conf antes que el helper.

### Respaldo a GTK

`org.freedesktop.impl.portal.desktop.gtk` es el backend que `x-d-p` usaba antes.
El backend de Cortetsu le reenvía la llamada, con los mismos argumentos y el mismo
`handle`, y devuelve su respuesta tal cual, cuando el shell no puede mostrar el
diálogo:

| Disparador | Cuándo |
|---|---|
| `ping` sin respuesta | El shell no corre, o corre sin el IPC `filechooser` (el `qs ipc` falla): respaldo inmediato. |
| Sin `shown` | El shell recibió la llamada pero no confirma el diálogo en `CORTETSU_FILE_CHOOSER_ACK_MS` (5 s). |
| No conecta | El socket privado no recibe conexión. |

No dispara el respaldo: que el usuario cancele (respuesta 1), que el shell cierre
el socket tras `shown` o responda fuera de la petición (respuesta 2), el plazo
de interacción de 30 min ni `Request.Close`. Una vez mostrado el diálogo de
Cortetsu, la llamada es suya. `Request.Close` durante el reenvío se propaga a la
`Request` de GTK. Si GTK tampoco está disponible, la respuesta es 2. La prueba
de contrato cubre: shell caído y GTK responde, shell vivo y no se llama a GTK,
sin `shown`, sin el objetivo `filechooser`, `Close` durante el reenvío y sin
GTK.

### API de `org.freedesktop.impl.portal.FileChooser`

Fuente: `/usr/share/dbus-1/interfaces/org.freedesktop.impl.portal.FileChooser.xml`.
Los tres métodos reciben `(o handle, s app_id, s parent_window, s title, a{sv}
options)` y devuelven `(u response, a{sv} results)`.

| Opción | Tipo | `OpenFile` | `SaveFile` | `SaveFiles` |
|---|---|---|---|---|
| `accept_label` | `s` | sí | sí | sí |
| `modal` | `b` | sí | sí | sí |
| `multiple`, `directory` | `b` | sí | no | no |
| `filters` | `a(sa(us))` | sí | sí | no |
| `current_filter` | `(sa(us))` | sí | sí | no |
| `choices` | `a(ssa(ss)s)` | sí | sí | sí |
| `current_name` | `s` | no | sí | no |
| `current_folder` | `ay` (con NUL final) | sí | sí | sí |
| `current_file` | `ay` | no | sí | no |
| `files` | `aay` (con NUL final) | no | no | sí |

Resultados: `uris` (`as`, solo `file://`), `choices` (`a(ss)`),
`current_filter` y, en `OpenFile`, `writable` (`b`, se omite: falso). Un filtro
es `(nombre, [(0 glob | 1 mime, patrón)])`; una opción de `choices` es
`(id, etiqueta, [(id, etiqueta)], seleccionada)` y, sin opciones, es un
booleano con `"true"`/`"false"`. Respuesta: 0 aceptado, 1 cancelado por el
usuario, 2 cualquier otro fin. `org.freedesktop.impl.portal.Request.Close()` no
recibe argumentos.

### Sandbox

Para una app Flatpak, `x-d-p` convierte las URIs devueltas en accesos del
portal de documentos. El backend solo debe devolver `file://` de rutas que
existen en el host; no resuelve symlinks (devuelve la ruta que eligió el
usuario). **No verificado:** la exportación a una app Flatpak real, porque el bus
privado no tiene portal de documentos (`Document portal fuse mount point
unknown` en el log de `x-d-p`). Es una comprobación de la QA física.

## Arquitectura

```
app ──► xdg-desktop-portal ──► cortetsu-file-chooser ──► shell (QML)
          (frontend)            D-Bus: impl.portal       socket 0600 + qs ipc
```

1. D-Bus activa `cortetsu-file-chooser` cuando `x-d-p` necesita el backend
   `cortetsu`. Ocupa `org.freedesktop.impl.portal.desktop.cortetsu` y sirve
   `/org/freedesktop/portal/desktop`.
2. Por cada llamada exporta `org.freedesktop.impl.portal.Request` en el `handle`
   (una `Request` por llamada, retirada al terminar) y valida las opciones.
3. Espera su turno (cola FIFO), comprueba con `qs ipc call filechooser ping` que
   el shell responde (3 s) y abre el diálogo por `shellprompt::ShellLink`: socket
   `$XDG_RUNTIME_DIR/cortetsu/chooser-<pid>-<token>.sock` con modo 0600 y
   `qs ipc call filechooser request <socket> <token>`.
4. Envía una línea JSON con la petición y espera `shown` y `done`.
5. Valida la respuesta contra el disco y la petición, y la devuelve como
   `(código, resultados)`.
6. Sin llamadas durante 30 s, o al desaparecer el bus, el helper termina.

## Contrato con el shell

El shell registra el IPC `filechooser` con dos funciones, igual que
`secretprompt` ([SECRET-PROMPTS.md](SECRET-PROMPTS.md)):

- `ping(): string` devuelve `"ok"`.
- `request(socketPath: string, token: string): void` conecta al socket (en
  5 s) y atiende un diálogo. Un diálogo por conexión; el helper no abre otra
  hasta cerrar la anterior.

Todo viaja por el socket, una línea JSON terminada en `\n`, en UTF-8.

### Helper → shell: la petición

```json
{
  "token": "3f9c…",
  "method": "open",
  "appId": "org.mozilla.firefox",
  "title": "Abrir archivo",
  "acceptLabel": "Abrir",
  "modal": true,
  "multiple": false,
  "directory": false,
  "filters": [
    {"name": "Imágenes", "patterns": [
      {"kind": "glob", "value": "*.png"},
      {"kind": "mime", "value": "image/jpeg"}]}
  ],
  "currentFilter": 0,
  "choices": [
    {"id": "enc", "label": "Codificación",
     "options": [{"id": "u8", "label": "UTF-8"}], "initial": "u8"}
  ],
  "currentName": "nota.txt",
  "currentFolder": "/home/dilan/Documentos",
  "currentFile": "",
  "files": []
}
```

| Campo | Significado |
|---|---|
| `token` | Cadena hexadecimal de 32 caracteres. El shell la repite en cada línea que envía. |
| `method` | `open`, `save` o `saveFiles`. |
| `appId` | Id de la app; `""` si no es válida o no hay. Solo `[A-Za-z0-9._-]`, hasta 255. |
| `title`, `acceptLabel` | Texto limpio (sin controles ni marcas bidireccionales; 256 y 64 caracteres). `acceptLabel` ya no lleva el subrayado de mnemónico; `""` pide la etiqueta por defecto. |
| `modal` | `true` por defecto. El diálogo es una capa de pantalla; `parent_window` no se reenvía. |
| `multiple`, `directory` | Solo en `open`. `directory` pide carpetas, no archivos. |
| `filters` | Hasta 32. Cada patrón es `glob` (sin `/`, hasta 128 caracteres) o `mime` (`tipo/subtipo`, admite `tipo/*`). Los filtros sin patrones válidos se descartan. Vacío en `saveFiles`. |
| `currentFilter` | Índice en `filters`, o `-1`. Si la app pidió un filtro que no estaba en la lista, el helper lo añade al final. |
| `choices` | Hasta 16 listas de hasta 64 opciones. Una lista sin `options` es una casilla y `initial` es `"true"` o `"false"`. |
| `currentName` | Nombre sugerido en `save`; un solo componente (`/` y controles pasan a `_`), `""` si falta. |
| `currentFolder`, `currentFile` | Rutas absolutas UTF-8 normalizadas, o `""` (relativa, con `..`, no UTF-8 o con NUL). Pueden no existir: el shell cae a la carpeta personal. |
| `files` | Nombres que `saveFiles` guardará en la carpeta elegida. |

### Shell → helper

Primero, en cuanto muestra el diálogo (el helper espera 5 s; si no llega,
responde 2 y cierra el socket):

```json
{"token": "3f9c…", "event": "shown"}
```

Después, una sola vez:

```json
{"token": "3f9c…", "event": "done", "accept": true,
 "paths": ["/home/dilan/Documentos/a.txt"], "filter": 0,
 "choices": {"enc": "u8"}}
```

| Campo | Regla |
|---|---|
| `accept` | `true` acepta; `false` es cancelar (respuesta 1). Falta o no es booleano: respuesta 2. |
| `paths` | Rutas absolutas UTF-8, sin `.` ni `..`, hasta 4096 bytes y 1024 elementos. `open`: archivos que existen (carpetas si `directory`); más de una solo con `multiple`. `save`: una ruta cuya carpeta existe y que no es una carpeta. `saveFiles`: una sola ruta, la carpeta. |
| `filter` | Índice en `filters`. Si falta, vale `currentFilter`. |
| `choices` | Objeto `id → id de opción` (o `"true"`/`"false"`). Un valor inválido se sustituye por `initial`. |

Sobrescribir en `save` es decisión del shell: debe pedir confirmación antes de
enviar `done`. En `saveFiles` el helper nunca sobrescribe: si el nombre existe,
devuelve `nombre (1).ext`, `nombre (2).ext`…

El socket cerrado por el helper significa «cierra el diálogo y no envíes
nada»: pasa con `Request.Close`, un llamante que desaparece y cualquier plazo.
Si el shell cierra el socket sin `done`, la respuesta es 2.

Reglas para el shell: no registrar ni imprimir la petición ni las rutas;
mostrar el diálogo en la pantalla enfocada con teclado exclusivo; Escape y
Cancelar envían `accept: false`.

## Comportamiento

- **Cola.** Un diálogo a la vez, en orden de llegada, con 8 peticiones como máximo (la
  visible y 7 en cola); la novena responde 2 al instante. El shell solo tiene una capa modal con
  teclado exclusivo (como los diálogos de contraseña, un cliente a la vez); varias
  capas a la vez robarían el foco. Rechazar con el diálogo ocupado fallaría sin
  motivo cuando dos apps piden a la vez. Una petición en cola que recibe
  `Close` sale de la cola sin llegar al shell. El tope acota los hilos.
- **Plazos.** `CORTETSU_FILE_CHOOSER_ACK_MS` (5000): del socket abierto a
  `shown`. `CORTETSU_FILE_CHOOSER_TIMEOUT_MS` (1 800 000): de `shown` a `done`.
  `ping` 3 s y la conexión hasta 10 s. En todos los casos la llamada termina con
  2 y el helper cierra el socket: nunca queda colgada. El plazo no corre mientras
  la petición espera su turno.
- **Cierre.** `Request.Close` y un llamante que desaparece
  (`NameOwnerChanged`) cierran el socket del diálogo y la llamada responde 2.
- **Reposo.** `CORTETSU_FILE_CHOOSER_IDLE_MS` (30 000) sin peticiones y el
  helper termina. Termina también si el bus se cierra.

## Privacidad

- `qs ipc` solo lleva la ruta del socket (`$XDG_RUNTIME_DIR/cortetsu/…`) y el
  token. Ninguna ruta, nombre de archivo, título ni `app_id` va en la línea de
  órdenes, en IPC ni en un log. El helper solo escribe mensajes fijos
  («no shell answers», «the shell did not connect»). La prueba de contrato
  comprueba que ni los argumentos de `qs` ni el stderr del helper contienen la
  ruta elegida, la carpeta sugerida, el nombre ni el título.
- El socket se crea con modo 0600 en un directorio 0700 y se borra al conectar.
- Una línea con otro token termina la petición con 2.

## Seguridad

- Tamaños: título 256 caracteres; `accept_label` 64; filtros 32 de hasta 128
  patrones de 128 caracteres; 16 listas de 64 opciones; 512 nombres en
  `saveFiles`; 1024 rutas en una respuesta; rutas de 4096 bytes, nombres de 255.
- Rutas: absolutas, UTF-8, sin NUL, `.` ni `..`; `current_folder` y
  `current_file` no válidos se tratan como ausentes. Los nombres sugeridos son
  un único componente. Los controles y las marcas bidireccionales
  (`U+202A–202E`, `U+2066–2069`, `U+200B–200F`) se quitan del texto mostrado y
  se sustituyen por `_` en los nombres que se guardarán.
- Tipos: una opción con tipo erróneo hace fallar la llamada, que `x-d-p` ya
  validó antes. Las claves desconocidas se ignoran.
- La respuesta del shell se vuelve a comprobar en disco: un shell confundido no
  puede devolver un archivo que no existe, una carpeta donde se pidió un archivo
  ni varios resultados a una app que pidió uno.
- Symlinks: se conservan y no se resuelven. Una URI a un symlink apunta a donde el
  usuario lo eligió.
- Archivos no UTF-8: el shell (QML usa UTF-16) no puede mostrarlos ni devolverlos
  sin pérdida; no se pueden elegir con este selector.
- El llamante no se autentica: cualquier proceso del mismo usuario puede llamar al
  nombre del backend en el bus. Es la misma confianza que el resto de backends de
  portal; un proceso sandboxed no puede alcanzarlo.

## Enrutado y rollback

Para que `x-d-p` use el backend hacen falta cuatro archivos de usuario:

| Archivo | Origen |
|---|---|
| `~/.config/xdg-desktop-portal/hyprland-portals.conf` | `config/portal/hyprland-portals.conf` (**este activa el backend**) |
| `~/.local/share/xdg-desktop-portal/portals/cortetsu.portal` | `config/portal/cortetsu.portal` |
| `~/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.cortetsu.service` | `config/portal/org.freedesktop.impl.portal.desktop.cortetsu.service` |
| `~/.local/bin/cortetsu-file-chooser` | lo instala el bundle de helpers |

`x-d-p` lee la conf y los `.portal` al arrancar; tras activarlos hay que
reiniciar `xdg-desktop-portal` (lo hace Dilan). **No medido:** si recarga en
caliente.

Rollback: borrar `hyprland-portals.conf` de usuario y reiniciar
`xdg-desktop-portal` devuelve el selector GTK. Borrar solo `cortetsu.portal`
también lo devuelve. Borrar el helper o el servicio con la conf puesta deja sin
selector (respuesta 2; ver la tabla de rollback). Orden seguro de retirada: conf,
reinicio del portal, después el resto.

## Instalación y generaciones

El binario es parte de `cortetsu-desktop-runtime`, y por tanto de la generación
nativa; `cortetsu/bin/cortetsu-file-chooser` es el punto estable que usa el
servicio de D-Bus (`$HOME/.local/bin/cortetsu-file-chooser`, como el prompter de
contraseñas). Revertir una generación cambia el binario sin tocar los archivos
de usuario. El instalador ya instala el wrapper (está en `native-helpers.tsv`),
pero **no** los tres archivos de `config/portal/`.

## La superficie (fase B)

`FileChooserHost.qml` es un `Scope` de `shell.qml` (detrás de `SecretPromptHost`).
Sin petición no hay ventana: el `LazyLoader` solo crea la capa mientras hay una
solicitud abierta. La ventana (`StyledWindow`, capa `Overlay`, teclado exclusivo)
cubre el monitor enfocado (`CortetsuHypr.focusedMonitor`) con un velo y centra el
diálogo (`FileChooserDialog`); si el monitor desaparece, pasa al enfocado. Una
petición en cola espera su turno en el host: solo hay un diálogo.

Teclado (todo el diálogo es operable sin ratón):

| Tecla | Acción |
|---|---|
| Letras y números | Salto al nombre que empieza así (el búfer vive 1,2 s) |
| Flechas, Inicio, Fin, RePág, AvPág | Mueven el cursor; con Mayús extienden la selección (múltiple) |
| Intro | Abre la carpeta o acepta el archivo bajo el cursor |
| Espacio | Marca o desmarca (múltiple) |
| Retroceso | Carpeta superior (con búsqueda activa, borra una letra) |
| Alt+Arriba | Carpeta superior |
| Ctrl+A | Selecciona todo (múltiple) |
| `/`, `~`, Ctrl+L | Escribir una ruta |
| Ctrl+H | Archivos ocultos |
| Tab / Mayús+Tab | Lugares, lista, ruta o nombre, filtro, opciones, Cancelar, Aceptar |
| Izquierda/Derecha en el filtro u opción | Cambian el valor |
| Esc | Cierra la confirmación, la ruta o la búsqueda; si no hay nada, cancela |

El foco es visible en cada elemento (anillo de la superficie) y cada control
tiene nombre accesible (`Accessible.name`). Lo que muestra:

- **Lugares.** Los directorios de `xdg-user-dirs` (`user-dirs.dirs`), Inicio,
  Recientes (de `~/.local/share/recently-used.xbel`, solo `file://`, los más
  nuevos primero) y los montajes de `/proc/self/mounts` en `/run/media/<usuario>/…`,
  `/media/…` y `/mnt/…`.
- **Lista.** `FolderListModel`, carpetas primero, tamaño y fecha con
  `CortetsuRegional.formatDate`. La fecha de los recientes es la de modificación
  del marcador. Una carpeta ilegible, inexistente, vacía o que carga muestra un
  estado propio. Un reciente que ya no existe avisa («ya no existe») en lugar de
  aceptarse.
- **Filtros.** Los globs se aplican directamente. Un patrón MIME se traduce a las
  extensiones que declara `/usr/share/mime/globs2`; `tipo/*` es cada tipo de esa
  familia. **Límite:** no se inspecciona el contenido (no hay magic bytes), de
  modo que un archivo con extensión engañosa se clasifica por su nombre. Sin la
  base MIME, el filtro MIME deja pasar todo y el diálogo lo dice. El selector
  de filtro y las opciones (`choices`) son selectores cíclicos o interruptores.
- **Guardar.** Campo de nombre con el nombre sin extensión preseleccionado,
  `current_folder` como carpeta inicial y, si el archivo existe, una pregunta de
  sobreescritura con «Elegir otro nombre» enfocado por defecto. `saveFiles` solo
  elige la carpeta.
- **Vista previa.** Con 860 px o más y una imagen bajo el cursor, un `Image`
  asíncrono con `sourceSize` acotado (el archivo no se decodifica a tamaño
  completo).
- **Tamaños.** Por debajo de 640 px desaparecen los lugares. Verificado en
  1280×720 y en 853×480 (1280×720 a escala 1,5); a esa escala la lista de
  lugares se recorta y se desplaza con el teclado.
- **Movimiento.** Solo con los tokens `motion*Ms` (cero con movimiento reducido),
  sin plazos que dependan de ellos.

Límites conocidos: no hay miniaturas de documentos ni de vídeo, no se resuelven
symlinks, y los archivos cuyo nombre no es UTF-8 no se pueden elegir (ver
«Seguridad»).

## Activación (fase C, hecha el 2026-12-05)

Aplicada en `0d68e6bf` (manifiesto) y `8d822996` (perfil `personal`). Los pasos
quedan como guía para otro equipo o perfil:

1. Instalador: tres entradas en `dotfiles/manifest.toml` con la etiqueta
   `file-chooser`, activa en `profiles/personal.toml`,
   copiando los tres archivos de `config/portal/` a las rutas de la tabla de
   «Enrutado y rollback». El helper ya llega por `native-helpers.tsv`.
2. Reiniciar `xdg-desktop-portal` (lo hace Dilan, con sudo si hace falta) y
   `cortetsu shell reload`: la recarga suave no aplica componentes nuevos
   (reiniciar `cortetsu-shell` si el host no aparece). Con `dbus-broker` falta
   comprobar que el servicio nuevo se ve sin reiniciar la sesión.
3. Verificar en la sesión real, sin teclear sobre la terminal de la sesión:
   `qs ipc call filechooser ping` devuelve `ok`; una app que pida un archivo
   (Firefox, una app Flatpak) muestra el diálogo en el monitor enfocado; con el
   shell parado, GTK responde.
4. QA física: Firefox, una app Flatpak (exportación por el portal de documentos),
   `gdbus`, dos monitores y escala 1,5.
5. Rollback: borrar `hyprland-portals.conf` de usuario y reiniciar el portal.

## Cuelgue con filtros (2026-12-11)

Cada «Guardar como» que traía un filtro dejaba el shell real al 100 % de CPU y
sin responder. Brave mandaba `*.[zZ][iI][pP]` y «Todos los archivos». El
diálogo nunca llegaba a verse, y Brave se quedaba esperando.

- **Causa:** el campo del nombre medía `parent.width * 0.5` dentro del `Flow`
  de nombre, filtro y opciones. Un `Flow` mide lo que sus hijos hasta que el
  layout le da ancho. Con el filtro al lado del nombre, la primera colocación de
  la ventana de capa oscilaba sin fin dentro de `polishItems`. La pila se obtuvo
  con gdb sobre un `qs` anidado.
- **Arreglo:** el campo toma el ancho de la columna del diálogo, que fijan las
  anclas del diálogo.
- **Por qué las pruebas no lo vieron:** `offscreen` no lo reproduce, así que la
  regresión es anidada (`test-cortetsu-file-chooser-window-runtime.py`, en
  `nested-regressions.py`). Con el arreglo retirado falla: 99 % de CPU e IPC
  mudo.

## Pruebas

- `cargo test --test file_chooser` en `cortetsu/desktop-runtime-rs`: contrato en
  bus privado (aceptar, cancelar, sin `shown`, sin respuesta, `Close`, llamante
  que desaparece, cola, respuesta fuera de la petición, sin shell, reposo, bus
  cerrado), el respaldo a GTK (shell caído, shell vivo, sin `shown`, sin el
  objetivo, `Close` durante el reenvío, sin GTK) y, con `xdg-desktop-portal`
  instalado, el enrutado real con los artefactos de `config/portal/`. Se omite sin `dbus-daemon`; `gdbus` y
  `xdg-desktop-portal` omiten solo su prueba. `CORTETSU_TEST_XDP` cambia la ruta
  de `xdg-desktop-portal`.
- `cargo test file_chooser` (unitarias): validación, filtros, opciones,
  respuestas contra el disco, nombres únicos y cola.
- `scripts/features/test-cortetsu-file-chooser-runtime.py`: el diálogo en
  `offscreen` con un HOME temporal (sin reproductor, notificaciones, batería ni
  ImageMagick). Cubre teclado, filtros por glob y MIME, selección múltiple, modo
  carpeta, guardar con confirmación, recientes, estados, vista previa y la
  geometría en 1280×720 y 853×480. `CORTETSU_RENDER_DIR=<dir>` guarda una captura
  de cada estado en los tres temas (`ink`, `washi`, `kurogane`).
- `scripts/features/test-cortetsu-file-chooser-e2e.py`: el helper real en un bus
  privado y el `FileChooserHost` real en un `quickshell` aislado (HOME y
  `XDG_RUNTIME_DIR` temporales, `qs ipc` real). Un arnés responde en lugar de la
  ventana, porque `offscreen` no tiene `layer-shell`: el diálogo se prueba en el
  test anterior y el protocolo (aceptar, cancelar, `Close`, cola) en este. Se
  omite sin `dbus-daemon`, `quickshell`, PyGObject o el helper compilado
  (`CORTETSU_TEST_RUNTIME` cambia su ruta).

## QA física (2026-12-05)

Activo en la sesión real (generación `20261205-135859-176905`). Con puntero
virtual (`scripts/integration/vinput.c`), sin teclas, contra
`org.freedesktop.portal.FileChooser` real y una carpeta de prueba:

| Caso | Resultado |
|---|---|
| OpenFile con filtros «Texto» e «Imágenes» | el filtro oculta `foto.png`; clic en `informe.txt` y «Abrir»: código 0 y su URI `file://` |
| SaveFile con `current_name` existente | «Guardar» muestra la confirmación; «Reemplazar»: código 0 y la URI |
| Cancelar | código 1, sin URIs; la capa desaparece |
| Monitor | el diálogo abre en el monitor enfocado (HDMI-A-1 y eDP-1) |
| Tema Ink en vivo | iconos de carpeta nítidos con el esquema real (la tenuidad era del arnés sin esquema) |
| Journal de `cortetsu-shell` | sin avisos |

La hora de las filas sigue la preferencia regional de reloj (12 h en esta
sesión). Pendiente en el seguimiento de [CONTINUATION.md](CONTINUATION.md#seguimiento):
Firefox y Flatpak reales, escala 1,5, teclado y el respaldo GTK en vivo.
