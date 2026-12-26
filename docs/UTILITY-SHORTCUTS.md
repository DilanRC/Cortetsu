# Atajos de utilidades: portapapeles, emojis, capturas, color y avisos

Estos atajos ya no abren programas ajenos al shell. Las combinaciones están en
`dotfiles/home/.config/hypr/variables.lua` y las órdenes en
`dotfiles/home/.config/hypr/hyprland/keybinds.lua`. Después de `cortetsu
install`, Hyprland solo carga los atajos nuevos con `hyprctl reload`.

Los que abren algo del shell usan un atajo global (`hl.dsp.global`), no una orden:
arrancar `qs ipc` costaba de 30 a 60 ms, y lo escrito entretanto iba a la ventana de
debajo. `test-shortcut-namespace.py` no deja volver a ello.

| Atajo | Qué hace |
|---|---|
| `SUPER+V` | Abre el historial del portapapeles (`modules/clipboard`). `clipse -listen` sigue guardando el historial. |
| `SUPER+.` | Abre el launcher en modo emoji. Si el launcher ya está abierto, lo cierra. |
| `Print`, `SUPER+SHIFT+S` | Captura de un área con la pantalla congelada (global `screenshotFreeze`). |
| `SUPER+SHIFT+ALT+S` | Captura de un área sin congelar (global `screenshot`). |
| `CTRL+ALT+R` y variantes | Graba con `cortetsu-record`; la misma tecla otra vez detiene y guarda. El Hub lo muestra venga de donde venga. |
| `SUPER+ALT+P` | Guarda los últimos 30 segundos del juego, si está encendido ([GAME_MODE.md](GAME_MODE.md#guardar-los-últimos-30-segundos)). |
| `SUPER+SHIFT+P` | `hyprpicker -a`, más un toast con el color copiado. |

## Emojis

`SUPER+.` usa el global `emoji`; `cortetsu emoji -p` hace lo mismo por IPC
(`customDock emoji`). El launcher se
abre con el texto `>emoji ` y se comporta como los demás modos (`>calc`,
`>scheme`):

- Para encontrar un emoji hay que escribir todas las palabras buscadas, en
  cualquier orden: `>emoji cara risa`, `>emoji 👍`, `>emoji nf-md-firefox`.
  Se muestran hasta 64 resultados.
- Con Enter o un clic se copia el carácter con `wl-copy`, se cierra el
  launcher y aparece un toast.
- Los datos salen de `cortetsu-emoji` sin argumentos. Si `cortetsu emoji -f`
  ya descargó la versión actualizada, se usa
  `~/.cache/cortetsu/emojis.txt`; si no, `data/emojis.txt`. Se cargan la
  primera vez que se usa el modo emoji y se quedan en memoria hasta recargar
  el shell.
- Si quieres que el modo aparezca en la lista de `>`, añade a `actions` en
  `~/.config/cortetsu/preferences.json` una acción con
  `"command": ["autocomplete", "emoji"]`.

El filtro está en `modules/launcher/services/EmojiSearch.js` y lo prueba
`tests/qml/launcher`.

## Capturas

1. `AreaPicker` muestra el selector. Al soltar, se oculta y 120 ms después
   ejecuta `cortetsu-area-capture <geometría> <png>`, para que la captura no
   incluya el oscurecido del selector.
2. La imagen se guarda en `$XDG_RUNTIME_DIR/cortetsu/cortetsu-shot-*.png`
   (`~/.cache/cortetsu` si la variable no existe), un directorio 0700 que el
   helper crea si no existe.
3. Aparece la vista previa (`modules/areapicker/ScreenshotPreview.qml`) en la
   esquina inferior derecha de la pantalla de la captura. Solo responde al
   ratón y no le quita el teclado a la aplicación activa.

| Botón | Acción del helper | Resultado |
|---|---|---|
| Copiar | `--copy` y después `--discard` | La imagen va al portapapeles y se borra el archivo temporal. |
| Guardar | `--save` | Se mueve a `<Imágenes>/Capturas/Captura_AAAA-MM-DD_HH-MM-SS.png` (`xdg-user-dir PICTURES`; si falla, `~/Pictures`). Si ese nombre ya existe, se añade `_2`, `_3`, etc. Un toast muestra la ruta. |
| Editar | ninguna | Abre el editor de Cortetsu sobre la captura. Lo dibujado va a un archivo nuevo y solo entonces se borra el anterior (`--discard`). |
| Leer (el escáner) | `--read` | La tarjeta enseña el texto de la imagen y lo que dicen sus códigos QR. |
| Descartar | `--discard` | Borra el archivo temporal. |

Si no eliges nada en 10 s, la captura se guarda. El plazo se detiene mientras
el puntero está sobre la tarjeta o hay una acción en marcha. Si haces otra
captura con la vista previa abierta, la anterior se guarda y la tarjeta
muestra la nueva. Si estabas dibujando, es la nueva la que se guarda y el dibujo
sigue. Cada acción recuerda su archivo, así que una captura nueva nunca
recibe la acción de la anterior. El modo portapapeles (`picker openClip` y
`openFreezeClip`) no abre vista previa: copia, avisa con una notificación y
borra la imagen.

### Dibujar sobre la captura

`modules/areapicker/AnnotationEditor.qml`. Se dibuja sobre los píxeles de la captura,
así que el archivo sale a su tamaño aunque la pantalla la enseñe más pequeña.
Con una escala fraccionaria (1,25) Qt no puede guardar cualquier medida: el editor
guarda la siguiente y `cortetsu-area-capture --fit` recorta lo que sobra. Si el
archivo no queda del mismo tamaño que la captura, se avisa y no se borra nada.

| Tecla | Herramienta | Tecla | Herramienta |
|---|---|---|---|
| 1 | Flecha | 6 | Marcador |
| 2 | Línea | 7 | Texto |
| 3 | Rectángulo | 8 | Número (cuenta solo) |
| 4 | Elipse | 9 | Pixelar |
| 5 | Lápiz | 0 | Tapar |

- Mayús mantiene rectas las líneas y cuadradas las figuras.
- Ctrl+Z deshace, Ctrl+Y o Ctrl+Mayús+Z rehace, Ctrl+C copia, Intro o Ctrl+S termina.
- Escape sale; con algo dibujado pide confirmarlo con otro Escape.
- «Pixelar» usa bloques de 8 píxeles como mínimo, y más grandes cuanto mayor es la
  zona. Para una contraseña usa «Tapar»: del relleno no se puede deducir nada.
  Los dos cubren píxeles enteros, también en el borde, y quedan bajo el resto del
  dibujo.
- Si desenchufas la pantalla, el editor pasa a otra con lo dibujado.

### Leer texto y códigos QR

«Leer» no copia ni abre nada: primero enseña lo que hay. Con «Copiar el texto» va al
portapapeles (o solo lo que hayas elegido con el ratón) y la captura se borra. De un QR se
ve el contenido entero; si es una dirección web, «Abrir la dirección» la abre en el
navegador. Mientras lees, la captura no se guarda sola.

Todo ocurre en este equipo: `magick` amplía la imagen al triple en gris, `tesseract` lee
el texto con los idiomas instalados entre español e inglés, y `zbarimg` los códigos. Una
zona de 560×230 tarda 0,7 s desde el botón hasta verla. Las líneas de las que
`tesseract` no está seguro no salen, para no inventar letras a partir de una foto.

Límites: dos códigos con acentos en la misma captura pueden salir mal escritos (con uno,
no); un texto en dos columnas se lee de lado a lado; y un corchete junto a letras pequeñas
a veces sale como paréntesis. Para leer mejor el inglés: `sudo pacman -S
tesseract-data-eng`.

El helper solo acepta en sus acciones archivos llamados
`cortetsu-shot-*.png`, para no mover ni borrar otro archivo por un error. Lo
prueban `area_capture_keeps_the_preview_image_and_runs_its_actions` en
`desktop-runtime-rs/tests/contracts.rs` y `tests/qml/areapicker`.

Si el shell se cierra con una vista previa abierta, el archivo temporal se
queda en `$XDG_RUNTIME_DIR`, que se vacía al cerrar la sesión.

## Toasts desde Hyprland o scripts

`modules/Shortcuts.qml` publica la IPC `toaster`:

```sh
cortetsu shell ipc toaster info "Título" "Mensaje" icono   # icono Material; vacío = info
cortetsu shell ipc toaster error "Título" "Mensaje"        # estilo urgente
```

La usan el atajo de `hyprpicker` y `utils/functions.lua` cuando
`~/.config/caelestia/cli.json` no es JSON válido. Antes ese aviso llamaba a
`caelestia shell toaster`, que ya no existe.

## Hablar con Claude

`SUPER+Y`, la acción «Hablar con Claude» del lanzador o
`cortetsu shell ipc claude toggle` abren un panel pequeño en la esquina. Intro
envía, `Mayús+Intro` hace un salto de línea y `Escape` cierra.

- Usa el programa `claude` y la sesión que ya tenga iniciada; Cortetsu no lee ni
  guarda ninguna credencial.
- Solo conversa: arranca con `--tools ""`, sin servidores MCP y sin tus ajustes
  ni hooks. No puede leer archivos ni ejecutar nada.
- Nada corre ni se envía hasta pulsar Intro. La pregunta va por la entrada del
  programa, así que no aparece en la lista de procesos.
- Cerrar el panel no corta la respuesta: al llegar avisa. «Detener» sí la corta.
- El botón de la terminal sigue la misma conversación en Claude Code, ya con sus
  herramientas y permisos normales.
- Las respuestas no cargan imágenes ni HTML, y sus enlaces solo abren webs.

La conversación del panel se olvida al reiniciar el shell; Claude Code guarda la
suya, como cualquier otra. Consume del mismo límite de uso.

Lo prueban `scripts/features/test-cortetsu-claude-runtime.py`, con un `claude`
falso, y `tests/qml/claude`.
