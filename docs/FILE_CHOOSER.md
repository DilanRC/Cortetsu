# Selector de archivos (portal FileChooser)

Cortetsu sustituye el diálogo de `xdg-desktop-portal-gtk` por una superficie
propia. «Abrir» y «Guardar como» de Firefox, Steam, Electron y Flatpak llegan a
`xdg-desktop-portal`, que llama a un backend; el backend es `cortetsu-file-chooser`
y el diálogo es del shell.

**Estado.** La fase A está hecha: investigación, backend Rust, contrato con el
shell y artefactos de enrutado. Faltan la superficie QML (fase B) y conectar el
enrutado en el instalador (sección «Para activarlo»). Mientras tanto no cambia
nada en la sesión: el portal sigue usando GTK.

## Piezas

| Archivo | Papel |
|---|---|
| `cortetsu/desktop-runtime-rs/src/file_chooser.rs` | `cortetsu-file-chooser`: backend D-Bus, validación, cola y plazos |
| `cortetsu/desktop-runtime-rs/src/file_chooser/tests.rs` | Pruebas unitarias de validación y respuesta |
| `cortetsu/desktop-runtime-rs/src/shellprompt.rs` | Puente con el shell (socket 0600 + `qs ipc`), compartido con los diálogos de contraseña |
| `cortetsu/desktop-runtime-rs/tests/file_chooser.rs` | Contrato D-Bus en un bus privado, con un shell falso y con `xdg-desktop-portal` real |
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
| Shell sin el IPC `filechooser`, o sin shell | El backend responde 2 en menos de 4 s. |

La consecuencia práctica: borrar la conf de usuario basta para volver a GTK, pero
borrar el helper con la conf puesta deja sin selector hasta que se borre la
conf. El instalador debe quitar la conf antes que el helper.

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

## Contrato con el shell (para la fase QML)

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

## Para activarlo

Pendiente antes de cambiar la sesión de Dilan:

1. Fase B: `modules/FileChooserHost.qml` con el IPC `filechooser` (`ping`,
   `request`), el contrato de arriba, teclado primero, filtros, selección
   múltiple, nombre y carpeta, confirmación de sobrescritura, lugares, recientes,
   vista previa, dos monitores y escala 1,5. Al añadir el IPC hay que regenerar
   el inventario (`scripts/verification/ipc-inventory.py`) y documentarlo en
   [IPC.md](IPC.md).
2. Decidir el respaldo: hoy un shell caído da respuesta 2 en lugar del selector
   GTK, y `x-d-p` no cae a GTK por su cuenta. La opción es que el helper reenvíe
   la llamada a `org.freedesktop.impl.portal.desktop.gtk` cuando `ping` falle
   (reenviar también `Close`).
3. Instalador: tres entradas en `dotfiles/manifest.toml` con una etiqueta
   propia (`file-chooser`) que se active en un perfil solo cuando exista la fase B,
   y el reinicio de `xdg-desktop-portal` en el paso de activación. Con
   `dbus-broker` (instalado) falta comprobar que el servicio nuevo se ve sin
   reiniciar la sesión.
4. QA física: Firefox, una app Flatpak (exportación por el portal de
   documentos), `gdbus`, dos monitores y escala 1,5.

## Pruebas

- `cargo test --test file_chooser` en `cortetsu/desktop-runtime-rs`: contrato en
  bus privado (aceptar, cancelar, sin `shown`, sin respuesta, `Close`, llamante
  que desaparece, cola, respuesta fuera de la petición, sin shell, reposo, bus
  cerrado) y, con `xdg-desktop-portal` instalado, el enrutado real con los
  artefactos de `config/portal/`. Se omite sin `dbus-daemon`; `gdbus` y
  `xdg-desktop-portal` omiten solo su prueba. `CORTETSU_TEST_XDP` cambia la ruta
  de `xdg-desktop-portal`.
- `cargo test file_chooser` (unitarias): validación, filtros, opciones,
  respuestas contra el disco, nombres únicos y cola.
