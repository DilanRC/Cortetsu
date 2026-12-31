# Clipboard QML — `Super+V`

## Objetivo

Reemplazar la apertura de Clipse con un drawer nativo de Cortetsu integrado en el mismo árbol de interacción que Overview, con nivel visual equivalente o superior al Dock y al launcher personalizado.

## Interacción

- `Super+V` abre/cierra el Clipboard.
- `Esc` cierra.
- `↑/↓` navegan.
- `Mayús+Intro` copia la entrada seleccionada y cierra.
- `Intro` la copia, cierra y la pega en la ventana de debajo: `Ctrl+V`, o
  `Ctrl+Mayús+V` si es un terminal (una imagen va siempre con `Ctrl+V`). Si la
  copia falla no pega nada y el panel sigue abierto. En un escritorio vacío solo copia.
- `Supr` elimina una entrada, y del disco su imagen. «Limpiar» hace lo mismo con todo
  lo que no está fijado. Solo se borran archivos de `~/.config/clipse/tmp_files`.
- `Ctrl+P` fija/desfija la entrada seleccionada (`P` sola, fuera de la búsqueda).
- `E` (fuera de la búsqueda) o el reloj de la tarjeta: se borra solo del historial en
  10 minutos; otra vez, se queda.
- El botón de pausa deja de guardar lo que copies; copiar y pegar sigue igual.
- Con el modo privado encendido no se lee lo copiado, y un ojo lo enseña hasta cerrar.
- `Ctrl+F` enfoca la búsqueda.
- clic selecciona.
- doble clic pega, como `Intro`; el botón de copiar solo copia.
- clic medio elimina.
- clic derecho fija/desfija.
- botones por tarjeta: pin, copiar y eliminar.

## Arquitectura

El contenido vive en `modules/RetainedSurfacesHost.qml`, una ventana overlay propia y
monitor-local. `ContentWindow.qml` conserva la composición histórica y desactiva su
`HyprlandFocusGrab` mientras el retained overlay está abierto, para que un clic interno
no se interprete como pérdida de foco. La ventana usa foco exclusivo mientras Clipboard
está activo y un `MouseArea` de fondo que solo cierra fuera del panel.

Módulos propios:

```text
modules/ClipboardController.qml
modules/clipboard/Wrapper.qml
modules/clipboard/Content.qml
modules/clipboard/ClipboardItem.qml
```

Integraciones upstream:

- `shell.qml`: instancia `ClipboardController`.
- `components/ScreenState.qml`: estado `clipboard` por pantalla.
- `modules/RetainedSurfacesHost.qml`: ventana, foco e input del retained overlay.
- `modules/drawers/ContentWindow.qml`: composición compatible y coordinación del focus grab.
- `modules/drawers/Panels.qml`: integra `Clipboard.Wrapper` en el árbol nativo.
- `hypr-user.lua`: `Super+V -> hl.dsp.global("cortetsu:clipboard")`.

## Backend

Clipse sigue siendo el backend de captura de historial mediante dos `wl-paste --watch`. Los arranca `cortetsu-privacy watch`, que pasa cada copia a `clipse -wl-store` o la descarta si hay una pausa; si ese ayudante no está, `execs.lua` arranca `clipse -listen` como antes. Pausa, caducidad y exclusiones están en [PRIVACY.md](PRIVACY.md). El QML reemplaza únicamente la interfaz TUI. El historial se consume desde `~/.config/clipse/clipboard_history.json` mediante `FileView` con vigilancia de cambios y escrituras atómicas.

Al cerrar el overlay, `Wrapper.qml` destruye el `Loader` del contenido pesado. `FileView`, `ListView`, previews y delegates dejan de existir mientras Clipboard está cerrado; no se mata el proceso completo de Quickshell porque ese proceso aloja las superficies de Cortetsu.

### Lo copiado sobrevive a su aplicación

En Wayland el contenido lo sirve la aplicación que copió: al cerrarla, `Ctrl+V`
no pegaba nada. `hyprland/execs.lua` arranca `wl-clip-persist`, que se queda con
una copia en memoria de todos los formatos. No guarda nada en disco.
Arranca con la sesión: `hyprctl reload` no lo lanza.

- Lo que lleva la marca de contraseña (`x-kde-passwordManagerHint`) no se
  conserva: sigue desapareciendo con su aplicación, y tampoco entra en el historial.
- Un gestor que no ponga esa marca y limpie el portapapeles solo si sigue siendo
  suyo dejaría la contraseña hasta la siguiente copia.
- Un contenido de más de 64 MiB tampoco: se comporta como antes.
- Solo el portapapeles normal, no la selección del ratón.
- Sin el paquete (`optional-tools` en `packages/arch.toml`) todo sigue como antes.
  Para quitarlo: `sudo pacman -R wl-clip-persist`.

`scripts/features/test-daily-keys-nested.py` lo comprueba con texto, imagen y una
copia marcada como contraseña, y prueba también `Intro`, `Mayús+Intro` y el borrado de imágenes.

## Diseño Cortetsu

La interfaz sigue el mismo sistema visual que Dock/Launcher:

- ningún color principal está hardcodeado;
- superficies, texto, bordes y acentos provienen de `Colours.palette` / `Colours.tPalette`;
- tamaños, radios y tipografía usan `Tokens`;
- el acento seleccionado usa `m3primary` y `m3secondaryContainer` del esquema activo;
- el panel usa capas tonales en vez de una caja negra fija, por lo que cambia correctamente con el esquema de Caelestia;
- header con icono, contador, filtros `All/Pinned` y `Clear`;
- buscador visual con shortcut `Ctrl+F`;
- tarjetas compactas con icono contextual para texto, comando, URL o imagen;
- preview real para imágenes;
- acciones independientes por tarjeta;
- selección, hover y foco con transiciones cortas coherentes con el Dock;
- footer con keycaps para las acciones principales.

La referencia visual es el mock-up premium generado durante el desarrollo, pero la implementación no copia colores fijos del mock-up: traduce la jerarquía, espaciado, tarjetas, controles y acento al esquema Material activo.

## Criterio de terminado

El módulo se considera estable cuando funciona con teclado y touchpad, conserva historial entre reinicios, conserva los clics dentro del panel, cierra solo al pulsar fuera, recibe `Escape` con foco exclusivo, no roba foco después de cerrar, descarga el contenido pesado al cerrarse, no rompe Overview/Dock/Launcher, responde correctamente al IPC del runtime Cortetsu y `cortetsu verify` reporta el estado esperado.
