# Selector de ventanas (Alt+Tab)

Sustituye el ciclo ciego `cycle_next` de Hyprland. Muestra las ventanas de todos
los workspaces y monitores por uso reciente y confirma al soltar Alt.

## Contrato

- Hyprland: `ALT + TAB` → `hl.dsp.global("cortetsu:switcher")` y
  `SHIFT + ALT + TAB` → `cortetsu:switcherPrev` (`dotfiles/.../hyprland/keybinds.lua`,
  variables `kbWindowCycleNext`/`kbWindowCyclePrev`), ambos con `repeating`
  (comprobado: el global se repite a la cadencia de teclado del compositor).
  No hay ningún bind sobre la tecla Alt: uno se come sus eventos, y un bind
  `release` sobre `ALT + ALT_L` no se dispara tras Alt+Tab.
- Quickshell: `cortetsu/modules/SwitcherController.qml` (atajos, IPC, estado),
  `modules/switcher/` (`SwitcherSurface`, las dos vistas `SwitcherStrip` con
  `SwitcherCard` e `SwitcherIcons`, la rueda compartida `SwitcherWheel`) y la
  lógica pura en `modules/switcher/SwitcherLogic.js`.
- IPC `switcher`: `next()`, `prev()`, `commit()`, `cancel()`, `isOpen(): bool`,
  `inspect(): string` (JSON: `open`, `visible`, `index`, `focusedMonitor`,
  `surfaceFrameMs`, `stripFrameMs`, `cards` y, por entrada, `address`, `class`,
  `title`, `workspace` e insignias). Referencia completa en [IPC.md](IPC.md).
- No es una de las banderas por pantalla de `SurfaceRegistry.js` (como el selector
  de archivos): una instancia para el asiento, en el monitor enfocado. Al abrir
  cierra los popouts del Hub y toda superficie exclusiva, y no se abre con el
  bloqueo activo (si éste se activa con la tira abierta, la cancela).

## Cómo funciona

1. El global abre el selector: la ventana se mapea y toma el teclado
   (`WlrKeyboardFocus.Exclusive`, capa Overlay) de inmediato.
2. La tira aparece a los 120 ms (constante propia, no un token de movimiento: con
   movimiento reducido valen 0 y el toque destellaría). Un toque que suelta Alt
   antes enfoca la ventana anterior sin dibujar nada. Una segunda pulsación, una
   letra, la rueda, etc. la muestran al instante.
3. La suelta de Alt llega a la ventana del selector (`Keys.onReleased`, `Key_Alt`) y
   confirma. Las pulsaciones siguientes de Tab con Alt mantenido las consume
   Hyprland y vuelven a disparar el global.
4. Si Alt se suelta antes de que la ventana tenga el teclado (menos de unos 15 ms
   tras Tab), la suelta no llega a nadie. Hyprland sí lo sabe: al mapearse la capa,
   `keybinds.lua` mira `hl.is_key_down` y, sin Alt, envía `cortetsu:switcherCommit`.
   Solo cuenta si lo abrió una tecla: por IPC el selector espera. Si aun así se
   perdiera, la tira queda **visible** esperando Enter, Esc o un clic. Cualquier tecla
   sin Alt cuenta como «Alt ya no está pulsado» y confirma.

## Teclas (con Alt mantenido)

| Tecla | Acción |
|---|---|
| Tab / Shift+Tab, ← →, ↑ ↓, rueda | siguiente / anterior (cíclico) |
| Suelta de Alt, Enter | enfoca la elegida (cambia de workspace o monitor si hace falta) |
| Esc, clic fuera | cancela sin cambiar el foco |
| Clic en una tarjeta | la enfoca y cierra (pasar el puntero no cambia la selección) |
| Una letra | salta a la siguiente ventana cuya clase o nombre de app empieza por ella (cíclico; la Q cierra) |
| Alt+\` (tecla física a la izquierda del 1, cualquier distribución) | recorre solo las ventanas de la misma clase (Shift: al revés) |
| Alt+Q | cierra la seleccionada; la tira se reordena y la selección sigue válida |
| Alt+1…9, 0 | mueve la seleccionada a ese workspace sin seguirla (los diez de la pantalla, como en el overview) |

Alt+Tab abre en la ventana anterior (índice 1; con una sola, la 0). Shift+Alt+Tab
como primera pulsación abre en la más antigua.

## Orden y filtro

- Ventanas válidas: `CortetsuHypr.isListedToplevel`, el mismo filtro del overview.
- Orden: uso reciente. `lastIpcObject.focusHistoryID` solo se refresca con una
  consulta `j/clients`, que los cambios de foco no provocan, y envejece entre dos
  cambios (comprobado en el arnés: el orden salía desfasado). `CortetsuHypr.focusRecency`
  lleva el orden propio del shell; las ventanas que nunca vio enfocadas siguen
  después por `focusHistoryID`.
- Urgencia: `HyprlandToplevel` no expone `urgent` (Quickshell 0.3.2); se sigue el
  evento `urgent>>ADDR` (`CortetsuHypr.urgentAddresses`) y se limpia al enfocar o
  cerrar la ventana.
- Audio: `CortetsuAudio.streams` casa con la ventana por `application.process.id` =
  `pid` y, si no, `application.process.binary` = clase sin distinguir mayúsculas.
  **Límite:** los navegadores con un proceso de audio aparte no casan por pid y solo
  lo hacen si el binario coincide con la clase. Un flujo en pausa también cuenta.

## Visual y coste

Un `CortetsuPopupSurface` (el material del tema) centrado, con hasta
nueve tarjetas a la vez y desplazamiento si hay más; la selección se desliza con
`motionStandardMs` y `easeOut` (sin rebote). Las tarjetas son propias, no
`WindowCard`: ese componente arrastra, selecciona al pasar el puntero y trae
acciones y tamaños del overview. Las miniaturas son capturas fijas
(`ScreencopyView`, `live: false`), pedidas al aparecer la tira y solo para las
tarjetas a la vista (≤ 9), con fundido corto; se liberan al cerrar. Sin captura, el
icono de la app.

La ventana existe solo mientras el selector está abierto (`LazyLoader`): en reposo
cuesta 0. **No se retiene** la superficie: medido en el arnés anidado (salida
headless a 60 Hz, 12 aperturas) el primer fotograma de la superficie tarda 6–16 ms
(mediana 9) y el de la tira 15–22 ms desde que se pide, alrededor de un vsync; con la
ventana retenida salió igual. RSS del shell con 6 ventanas: 584 MiB cerrado,
596 MiB abierto, 582 MiB tras cerrar. Con movimiento reducido todo es instantáneo.

### Dos estilos

Ajustes › Overview › Alt+Tab elige la vista (`SurfaceRegistry.js`, componente
`switcher`; IPC `variants set switcher strip|icons`). Las dos leen la misma
selección del controlador y responden a las mismas teclas, puntero y rueda; solo
cambia el dibujo, y solo se construye la elegida, al mostrarse.

- **Tejido** (`strip`, por defecto): la tira de tarjetas descrita arriba, con
  captura de cada ventana.
- **Clásico** (`icons`): el icono de la app de cada ventana en filas de hasta
  diez, tres filas a la vista (el resto se desplaza para mantener la selección),
  y debajo el título de la elegida con su app, escritorio, monitor si es otro,
  urgencia y sonido. No captura ninguna ventana: abre sin copia de pantalla y no
  enseña su contenido. Cada icono lleva su escritorio y un punto rojo de
  urgencia o del acento si suena.

## Límites conocidos

- La lista es una instantánea al abrir: una ventana que se cierra por su cuenta con
  la tira abierta no desaparece de ella (Alt+Q sí la quita al momento, aunque la app
  pida confirmar y siga abierta).
- Enfocar una ventana de un workspace especial reutiliza `hl.dsp.focus({ workspace })`
  como el overview; si ese especial ya está visible, la acción es la de Hyprland.
- Con Alt derecho (AltGr en latam) no hay suelta de `Key_Alt`: confirma con Enter o
  con la primera tecla sin Alt.
- Las miniaturas necesitan la captura de ventanas del compositor; en el Hyprland
  anidado salen negras, así que su aspecto real y el fundido no se han podido valorar
  fuera de una sesión con captura de ventanas.

## Cómo probar

- Lógica pura: `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/tests/qml/switcher`
  (y `.../hypr` para urgencia y recencia).
- Anidada (Hyprland aislado, teclado virtual, cuatro clientes en cuatro workspaces):
  `python3 scripts/integration/ws2_run.py --workspace 3 --timeout 600 LOG -- python3 scripts/features/test-cortetsu-switcher-runtime.py`.
  Con `--variant icons` recorre el mismo flujo con la vista Clásico; las dos
  forman parte de `scripts/verification/nested-regressions.py`.
- Vista Clásico y su tarjeta de Ajustes, en Quickshell con fuentes reales (de una a
  cuarenta ventanas, auditoría de layout, clic, guardado):
  `python3 scripts/features/test-cortetsu-switcher-variants-runtime.py`.
- No se inyectan teclas en la sesión real. En vivo, `qs ipc call switcher inspect`
  es de solo lectura.

## Reversión

Devolver las dos líneas de `keybinds.lua` a `hl.dsp.window.cycle_next()` (con
`{ next = false }` para el anterior) y quitar `SwitcherController {}` de
`cortetsu/shell.qml`; `cortetsu shell reload` adopta el cambio.

## Corte con Hyprland (7.2)

Si una ventana se cierra mientras Hyprland ha soltado al shell, su tarjeta se retira en
cuanto el shell vuelve a leer la lista del compositor, y queda elegida la siguiente.
Prueba: `scripts/features/test-compositor-cut-nested.py`, con un corte real.
