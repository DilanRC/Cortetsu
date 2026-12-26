# Atajos editables

Un único editor («Atajos y teclados») y una lista de solo lectura en Ajustes ›
Atajos leen el mismo helper, `cortetsu-keybinds` (Rust, `cortetsu/keyboards`;
ver [KEYBOARDS.md](KEYBOARDS.md)).

## Capas y precedencia

| Capa | Archivo | Dueño |
|---|---|---|
| Valores por defecto | `~/.config/hypr/variables.lua`, `hyprland/keybinds.lua` | generación (solo lectura) |
| Usuario | `~/.config/hypr/hypr-user.lua` | generación (solo lectura) |
| Ediciones | `~/.config/cortetsu/keybinds.json` → `~/.config/hypr/cortetsu-keybinds.lua` | el editor |

`hyprland.lua` aplica las ediciones así: las variables `kb*` cambiadas antes
de cargar los módulos; las combinaciones quitadas (`hl.unbind`) y los binds
añadidos después de `hypr-user.lua`. Gana la edición, luego `hypr-user.lua`,
luego los valores por defecto. El archivo de ediciones vive fuera de las
generaciones: promover, actualizar o hacer rollback no lo toca. Si está roto,
Hyprland lo ignora, avisa y carga el resto.

## Lo que hace el editor

- Variables `kb*`: cambiar, quitar, restablecer. Los prefijos de modificadores
  (`kbGoToWs`…) no se ofrecen.
- `hypr-user.lua`: un bind que solo lanza un comando o un global se mueve
  quitando su combinación y añadiéndolo en la capa de ediciones; el archivo no
  se reescribe. Uno con lógica Lua se edita a mano.
- Aplicaciones: añadir y quitar.
- Teclas fijas de `keybinds.lua` (brillo, volumen, multimedia): solo lectura.

Cada cambio guarda un snapshot (nombre en UTC; se conservan 20) en
`~/.local/share/cortetsu/snapshots/keybinds/`,
escribe de forma atómica, valida el Lua con `luac`, recarga Hyprland y
comprueba en `hyprctl binds -j` la combinación nueva con su descripción
(`cortetsu:<variable>` o `cortetsu-keybinds:<id>`). Si no coincide, restaura el
snapshot y recarga.

## Alt+Tab

`kbWindowCycleNext` (`ALT + TAB`) y `kbWindowCyclePrev` (`SHIFT + ALT + TAB`)
abren el selector de ventanas de Cortetsu (los globales `cortetsu:switcher` y
`cortetsu:switcherPrev`), ya no el ciclo ciego de Hyprland. Siguen siendo
variables `kb*` editables; el contrato, las teclas dentro del selector y sus
límites están en [SWITCHER.md](SWITCHER.md).

## Aplicaciones

| Atajo | Abre | Antes |
|---|---|---|
| `SUPER+R` (`kbObsidian`) | Obsidian | Todoist, sin instalar |
| `CTRL+SUPER+D` (`kbWhatsapp`) | WhatsApp (ZapZap) | Discord, sin instalar; Legcord sigue en la tecla de calculadora |
| `SUPER+ALT+G` | Steam | ChatGPT, sin instalar |

Obsidian y WhatsApp vienen al espacio actual si ya están abiertos, como Spotify con
`SUPER+M`. Los espacios especiales `communication` y `todo` ya no existen. Se cambian en
Ajustes › Atajos y teclados.

`SUPER+J` cambia la división de la ventana en uso (`hl.dsp.layout("togglesplit")`).
Hasta el 2026-12-26 no hacía nada: `hyprctl dispatch` ya no acepta la forma antigua.

## Combinaciones aceptadas

- Con Super, o con Ctrl + Alt.
- Solas: teclas XF86 (multimedia, OMEN = `XF86Launch2`, calculadora), `Print`
  y F13–F24 (Copilot es `SUPER + SHIFT + F23`).
- Rechazadas: Ctrl/Alt/Shift sin Super (son de las aplicaciones: `CTRL + End`,
  `CTRL + Down`), F1–F12 solas, AltGr (escribe caracteres en latam) y las que ya
  usa otra acción.

## Teclas del HP Victus

| Tecla | Evento | Acción por defecto |
|---|---|---|
| OMEN | `KEY_PROG2` en «HP WMI hotkeys» → `XF86Launch2` (latam) | Hardware Center salvo con pantalla completa (`cortetsu:hardwareKey`) |
| Copilot | Super+Shift+`KEY_F23` en el teclado AT | Panel de acciones rápidas (`cortetsu:osd`) |
| Calculadora | `KEY_CALC` → `XF86Calculator` | Sin asignar: no hay calculadora gráfica instalada; el cálculo del lanzador es `>calc` |
| Fn+Esc | `KEY_FN_ESC` (465) en «HP WMI hotkeys» → `XF86Fn_Esc` (latam) | Hardware Center en la página Sistema salvo con pantalla completa (`cortetsu:hardwareSystem`) |

- Los binds viven en `config/hypr-user.lua`; el editor («Atajos y teclados») los
  muestra como editables: cambiarlos o quitarlos es la reversión de cada uno.
- Eventos comprobados por capacidad del dispositivo y keymap latam; la
  pulsación física está pendiente (abajo).
- Fn+Esc: `libinput debug-events` registró `KEY_FN_ESC (465)` en el
  dispositivo HP WMI en dos sesiones distintas (2026-10-14 y 2026-10-23). HP
  la rotula «información del sistema», así que abre Hardware Center en
  Sistema; otra pulsación con Sistema a la vista lo cierra, y con otra página
  abierta cambia a Sistema. Igual que OMEN, no hace nada sobre una ventana a
  pantalla completa del monitor enfocado (Fn+Esc está junto a Esc). Un
  segundo informe de la misma pulsación en menos de 400 ms se descarta, y el
  bind no lleva `repeat`: mantenerla pulsada dispara una vez
  (`test-hp-keys.py` lo comprueba). El inventario de teclados la sigue
  marcando reservada: no se ofrece como tecla libre.
- `F23` y `Shift+F23` solos no se capturan; quedan para las aplicaciones, y
  Copilot no dispara el lanzador de la liberación de Super.
- OMEN no hace nada si el monitor enfocado muestra una ventana a pantalla
  completa (un juego, un vídeo): una pulsación accidental no le quita el foco
  ni el teclado. Un fullscreen en otro monitor no la bloquea, y una ventana
  maximizada tampoco. `SUPER + H` (`cortetsu:hardware`) abre el Hardware Center
  siempre. La regla está en `cortetsu/modules/CortetsuFullscreen.js` y la prueba
  `cortetsu/tests/qml/hardware/tst_OmenFullscreen.qml`. Copilot tampoco abre
  nada sobre pantalla completa: el atajo `osd` de
  `cortetsu/modules/Shortcuts.qml` lo ignora.
- Regresión: `scripts/integration/test-hp-keys.py` pulsa esos códigos con un
  teclado virtual `latam` contra un Hyprland anidado con los mismos binds.

### Gestos del touchpad

Se eligen en Ajustes → Dispositivos → Touchpad y gestos, con 3, 4 y 5 dedos si
el touchpad los anuncia (se lee de `/proc/bus/input/devices`; el ELAN de este
portátil anuncia cinco). De serie:

| Gesto | Acción |
| --- | --- |
| 3 dedos arriba | escritorio especial |
| 3 dedos abajo | mostrar u ocultar el especial |
| 4 dedos a los lados | cambiar de escritorio, siguiendo los dedos |
| 4 dedos abajo | menú de sesión (nunca suspende directamente) |

Cada dirección admite superficies de Cortetsu, la ventana de delante, la música,
capturas, bloquear o abrir una aplicación. Pellizcar puede ampliar la pantalla.

- Se guardan en `preferences.json`: `gestures` (`"4:left": "media:next"`, solo lo
  que difiere de lo de serie, `"none"` apaga) y `touchpad`. Las acciones válidas
  están en `cortetsu/modules/Gestures.js`; un valor desconocido se ignora.
- Una dirección continua («A los lados», «Pellizcar») ocupa el sitio de las dos
  que cubre: Hyprland rechaza ambas a la vez.
- Escritorios, especial y ampliación los hace Hyprland. Lo demás llega al shell
  como atajo global y con la sesión bloqueada no hace nada.
- Para volver a lo de serie: «Restablecer» al final de la página.

### Pruebas físicas pendientes (PENDING_PHYSICAL)

1. OMEN: pulsarla abre el Hardware Center; otra vez lo cierra. Con Core Keeper
   a pantalla completa no debe pasar nada; `SUPER + H` sí lo abre.
2. Copilot: abre el panel de acciones rápidas; con un juego en primer plano no
   debe interferir con el juego.
3. Fn+Esc: abre Hardware Center en Sistema; otra vez lo cierra. Con un juego
   a pantalla completa no debe pasar nada.
4. Calculadora: `KEY_CALC` en el teclado AT; sin acción hasta elegir una.
5. Cinco dedos: elegir una acción en Ajustes y probar el gesto. El touchpad
   anuncia cinco (`BTN_TOOL_QUINTTAP`); falta verlo con la mano.

## Migración

`~/.config/hypr/hypr-vars.lua`, donde escribía el editor anterior, nunca se
cargó. No se importa: sus valores cambiarían atajos que hoy funcionan. Se deja
en su sitio para consultarlo.

## Reversión

Borrar `~/.config/cortetsu/keybinds.json` y `~/.config/hypr/cortetsu-keybinds.lua`
y ejecutar `hyprctl reload` vuelve a los atajos de la generación.

## Lanzador: apertura y cierre

- El lanzador es un único estado entre pantallas: como mucho una lo tiene
  abierto. Super (y `drawers toggle launcher`, `customDock launcher`) lo
  cierra esté donde esté; antes, con el puntero en el otro monitor, lo movía
  allí en lugar de cerrarlo.
- Escape lo cierra; un clic dentro de su pantalla pero fuera del panel también,
  igual que Hardware, Portapapeles, Pantallas y Fondos.
- Super como modificador (`SUPER + 1`, `SUPER + arrastre`) no lo abre: Hyprland
  descarta el bind de liberación de `SUPER_L` cuando hubo otra tecla o botón.
- Diagnóstico: `cortetsu shell ipc drawers launcherScreens` lista las pantallas
  con el lanzador abierto. Si se ve abierto y la salida está vacía, el estado
  ya cerró y la superficie no recibió un fotograma nuevo (compositor); si la
  salida no está vacía, el fallo es de estado.
- Regresión: `scripts/integration/test-launcher-dismiss.py`.

## Dentro de la vista general

Con la vista general abierta (sin escribir en el filtro):

| Tecla | Acción |
| --- | --- |
| Flechas, Tab, Mayús+Tab | Mover la selección |
| Intro, Espacio | Ir a la ventana |
| Supr | Cerrar la ventana |
| F | Alternar flotante |
| `/`, Ctrl+F | Filtrar por título o aplicación |
| 1–9, 0 | Ir al espacio 1–10 de esta pantalla (eDP-1: 1–10; HDMI-A-1: 11–20) |
| Alt+1–9, Alt+0 | Enviar la ventana seleccionada a ese espacio sin cerrar la vista |
| Escape | Cerrar |

Estas teclas son del QML de la vista general, no de Hyprland, y la hoja de
atajos (SUPER+F1) no las lista.
