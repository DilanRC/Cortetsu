# Arquitectura de Cortetsu

Arquitectura vigente del shell y sus límites. La dirección de producto está en
[CORTETSU_ARCHITECTURE.md](CORTETSU_ARCHITECTURE.md); el contrato del runtime
nativo (Rust/Go, schema 2) en [migration/NATIVE-RUNTIME.md](migration/NATIVE-RUNTIME.md);
las generaciones, la instalación y el rollback en [RUNTIME.md](RUNTIME.md).
Las decisiones están en los ADR de [`architecture/`](architecture/).

## Código

- El constructor (`cortetsu/bin/build-runtime.sh`) copia `modules`,
  `components`, `utils`, `services`, `theme`, `data` y `assets` en staging y
  promueve una generación inmutable. No hay base vendorizada; los archivos
  derivados de Caelestia Shell `v2.4.0` están listados en
  [PROVENANCE.md](PROVENANCE.md).
- `cortetsu-platform compose-loader` separa en staging `shell.qml` (un cargador)
  de `main.qml` (el shell) y escribe el `qmldir` de cada carpeta. El shell se
  carga por `file:` para usar la caché de QML de Qt, así que los imports son
  siempre de carpeta y relativos: `import qs.…` y `import "Archivo.qml"`
  detienen el build. `shell.qml` fija `QV4_GC_TIMELIMIT=0`: el
  recolector incremental de Qt 6.12.1 borra propiedades de objetos vivos
  (QTBUG-152364; [reproducción y comparación con el
  parche](evidence/qt-gc-incremental/README.md)). Se quita cuando el Qt mínimo
  admitido lleve el commit `05e8f27e726c` y pasen tres `cortetsu realm qa`.
  Con los popouts corregidos, cinco QA completas pasan también sin él; se
  conserva porque el defecto de Qt sigue ahí para cualquier otro objeto.
- Ningún `on<Propiedad>Changed` escribe la propiedad que vigila: si su
  condición de parada se pierde, la escritura no termina nunca. Quien cierra un
  popout llama a `close()`. Lo comprueba
  `scripts/features/test-qml-self-writing-handlers.py`.
- `cortetsu/modules`, `cortetsu/components`, `cortetsu/services`: superficies,
  componentes y servicios QML de primera parte.
- Crates Rust en las carpetas `*-rs`, `cortetsu/keyboards`,
  `cortetsu/notification-helper` y `cortetsu/rescue`; coordinador Go e IPC en
  `cortetsu/protocol/`. Los helpers Python retirados se conservan como
  oráculos congelados en `tests/reference/python-runtime/` y solo los usan las
  pruebas de paridad.

## Superficies e input

El Bottom Hub usa un `PanelWindow` propio únicamente para la barra inferior: botones, iconos de aplicaciones, rueda, clics y acciones simples.

Los overlays interactivos que necesitan scroll complejo, foco, teclado o una máscara de input coordinada permanecen en `modules/drawers/ContentWindow.qml`. Bottom Hub reutiliza su contenido, pero sustituye la geometría lateral: notificaciones, Quick Settings y popouts tienen anclajes inferiores fijos. `BarWrapper` permanece únicamente como adaptador de contrato de ancho cero y nunca carga una barra visual.

La migración de `Panels.qml` localiza cada componente por tipo e `id` y modifica solo ese bloque. El checker aplica la misma regla; una cadena de anclajes presente en otro componente no puede satisfacer la validación.

`ContentWindow.qml` es una superficie de integración compartida, no un archivo exclusivo del patch de Overview. Clipboard, Hardware Center y Display Manager extienden las mismas cadenas de layer, keyboard focus, input mask, focus grab y cierre. El preflight de Bottom Hub debe preservar esos miembros y validar el estado semántico compuesto; no debe exigir que el archivo vuelva a ser byte por byte el resultado del patch base.

El launcher es una superficie nativa de Cortetsu y se desplaza 72 px para aparecer visualmente unido al Bottom Hub.

## Wallpaper Manager

Wallpaper Manager sigue el límite `ScreenState -> WallpaperController -> ContentWindow -> Panels -> wallpaper/Wrapper -> Content`. `wallpaperManager` es un estado por pantalla y participa en layer overlay, foco OnDemand, máscara nula, focus grab, scrim y cierre en fullscreen. `SurfaceRegistry.js` es el único inventario de superficies y de sus grupos de exclusión (launcher, session, dashboard, settings, sidebar/notificaciones y las siete retenidas); `OverlayPolicy.js` y `CortetsuOverlayPolicy.js` aplican esos grupos (ver `docs/SCREEN_STATE_MIGRATION.md`). Cada controlador la aplica en todas las pantallas. Además, cada `wallpaper/Wrapper` observa esos estados en todas las pantallas, por lo que un shortcut, drawer o gesto nativo que no pasa por un controlador también cierra Wallpaper Manager y ejecuta `stopPreview`.

`OrbitModel.js` es la fuente determinística para filtros de categoría, resolución exacta/alias único de `actualCurrent`, wrap, intención de wheel, satélites y prefetch. La órbita excluye el índice seleccionado y queda limitada a 11 thumbnails cuando el presupuesto visible es 12; una ventana separada de hasta 18 imágenes a 128 px precarga sólo vecinos. `Content.qml` posee el gate de presentación y el timer de preview usa el token `wall_utility.orbit_motion` de `ui.toml`. `CortetsuWallpapers.qml` es el backend first-party y conserva el ACK del state-file como fuente de verdad: `apply()` y `applyRandom()` comparten una transacción con generación, timeout y señales de éxito/error. Wallpaper Manager muestra Cosmic sólo tras el ACK real; Launcher mantiene su superficie hasta el éxito y bloquea solicitudes duplicadas.

El contrato machine-readable de Wall Utility BCDE vive en `cortetsu/contracts/wall-utility.json` y se transporta en la raíz de cada generación como `wall-utility.json`. `ui.toml` sigue siendo la fuente canónica de diseño: los valores `[wall_utility]` son referencias simbólicas resueltas por `cortetsu-platform theme compile` (`cortetsu/platform-rs/src/theme.rs`) y consumidas por Wallpaper Manager. `CortetsuWallpapers.qml` posee apply y ACK; `CortetsuShellState.forScreen(screen)` posee apertura monitor-local; `WallpaperController.open(screen)` recibe acciones del Bottom Hub y `openActive()` resuelve el monitor enfocado. Cosmic queda restringido al pulso de éxito confirmado.

## IPC

La referencia de destinos y funciones IPC del shell está en [IPC.md](IPC.md),
generada desde el código con `scripts/verification/ipc-inventory.py`.
Los contextos (perfiles integrados) están en [CONTEXTS.md](CONTEXTS.md).
