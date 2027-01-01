# Wallpaper Manager

`SUPER + W` opens the native Cortetsu Wallpaper Manager on the focused screen. The Bottom Hub thumbnail opens it on that Hub's screen.

The manager uses the first-party `CortetsuWallpapers` service for preview, apply, random and category metadata. It never invokes a second wallpaper command or assumes a wallpaper directory. Previewed dynamic colours remain owned by `CortetsuWallpapers` and `CortetsuColours`.

Apply is a shared transaction across Wallpaper Manager and Launcher. The service marks the request as pending, invokes `cortetsu-wallpaper-select`, and completes the wallpaper stage only when the XDG state file reports the requested path. When Smart scheme is enabled, it then runs `cortetsu-apply-wallpaper-colors` and waits for a zero exit status before emitting success. A bounded timeout or dynamic palette failure emits failure, clears the pending state and releases the preview colour lock. Wallpaper Manager emits its short Cosmic pulse only from this combined success signal; Launcher remains open while applying, disables duplicate wallpaper requests and closes only after the matching success acknowledgement.

V2 opens neutrally: it reselects `Wallpapers.actualCurrent`, aligns the orbit and focus, and does not preview. Path resolution uses an exact match first, then a basename only when it identifies one list entry, so canonical symlink paths remain safe and duplicate names never select arbitrarily. Explicit navigation coalesces wheel and touchpad deltas at 120 angle units or 40 pixel units. Each event emits at most one move and leaves a residual below its threshold; the preview timer uses `ui.toml`'s `wall_utility.orbit_motion` token and previews only the final stable candidate. Navigation replacement, category/model changes, close, Apply and Random cancel it. Every way of closing it calls `stopPreview`.

Wall Utility BCDE ownership is declared in `cortetsu/contracts/wall-utility.json`. `CortetsuWallpapers.qml` owns the apply transaction and the ACK from `~/.local/state/cortetsu/wallpaper/path.txt`; `CortetsuShellState.forScreen(screen)` owns the monitor-local surface; `WallpaperController.open(screen)` is the BottomHub entry point and `openActive()` is the active-monitor entry point. The Cosmic brand pulse is emitted only after a confirmed successful apply.

It is a normal window (`SurfaceWindowsHost.qml`), one for the seat: opening it closes the open overlays, and nothing else closes it but `SUPER + W`, Escape, its X or the window manager. Applying a wallpaper leaves it open; «Aceptar» applies and closes.

V2.1 uses a floating orbit instead of the former full opaque panel. A light `m3scrim` preserves contrast while the real desktop remains visible; only categories and metadata/actions use translucent `m3surfaceContainerHigh` surfaces. The orbital view has one central crossfading crop and at most eleven octagonal satellite images. The selected image is never duplicated in the orbit. Scale, opacity, z-order and outlines derive from orbit depth and hover state.

Images load asynchronously at bounded source sizes through the shared Qt image cache. A prefetch window capped at 18 thumbnails warms only six entries beyond the visible budget, even for a 300-item model. Entry motion is latched until the current hero and seven essential thumbnails are `Ready` or `Error`, so incomplete geometry is never presented; subsequent navigation keeps the manager visible while textures swap. Metadata distinguishes `Current` from `Preview`, truncates long filenames, and keeps Apply primary and Random secondary.

## Installation and rollback

Do not run deployment during development. Default staging never writes a live target:

```bash
python3 scripts/features/install-wallpaper-manager.py --stage /tmp/cortetsu-wallpaper-stage
```

`update-wallpaper-manager.py` has the same stage-only contract and refuses to overwrite an existing stage.

At an approved deployment use explicit `--apply`; it validates all exact targets, wires a temporary copy with `display,wallpaper`, and prepares `Wallpapers.qml` fail-closed. A pristine v2.3.0 service receives the patch. A service that already has every V1 generation, cancellation, queue, request-token, and stale-result guard is retained unchanged for a V1→V2 upgrade. Any partial or conflicting service aborts before backup or replacement. Before changing a live target, the installer writes the complete backup manifest; replacements use same-filesystem temporary files plus `os.replace`. Any post-mutation exception automatically restores the manifest before failing. The installer then preflights launcher JSON and writes a timestamped manifest-backed backup before replacing any target:

```bash
python3 scripts/features/install-wallpaper-manager.py --apply --production \
  --live /etc/xdg/quickshell/caelestia \
  --usercfg /home/dilan/.config/caelestia/shell.json \
  --hypr-usercfg /home/dilan/.config/caelestia/hypr-user.lua \
  --backup-root /home/dilan/.local/share/cortetsu/upstream/snapshots
```

Run the privileged file install as Dilan, not through a root environment with an implicit `$HOME`; use `pkexec env HOME=/home/dilan ...` or an equivalent sudo command with all three explicit user paths above.

Rollback restores that timestamped backup, including `services/Wallpapers.qml`, the owned modules, `hypr-user.lua`, and `shell.json`:

```bash
python3 scripts/features/install-wallpaper-manager.py --rollback /path/to/wallpaper-manager-timestamp
```

The deployed V2.1 rollback point is `/home/dilan/.local/state/cortetsu/backups/wallpaper-manager-20260831-180047-459217`.

The configurator itself is idempotent, preserves file mode, and creates no backup when no change is required.

## Gates

```bash
for script in scripts/features/test-*.py scripts/features/validate-*.py scripts/features/eval-*.py; do
  PYTHONDONTWRITEBYTECODE=1 python3 "$script"
done
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/modules/wallpaper/tests
```

## Atenuación del fondo (F5 W-1)

Ajuste de Ajustes › Fondo y widgets (`WallpaperSection.qml`), guardado en `preferences.json`.

`wallpaperDim` (entero 0 a 80, por defecto 0). Una capa negra de `background/WallpaperDim.qml` por salida, dentro de la ventana `cortetsu-background` y por debajo de los widgets del escritorio.

- **Coste cero a 0 %.** `Background.qml` usa `WallpaperDimLayer.qml`, que carga la capa (un `Loader`) con el primer valor por encima de 0 y la descarga con un temporizador cuando acaba el fundido hacia 0. Sin capa no hay nodo en la escena. El temporizador, que usa la misma constante que el fundido (`fadeMs`, que la capa recibe de `WallpaperDimLayer`) más 50 ms de margen, y no la opacidad de la propia capa, decide la descarga: leer `item` en `active` del `Loader` crea un bucle de enlaces.
- **Fondos animados.** Orbital es un proceso aparte que dibuja en la capa `background` de Wayland. La ventana de Cortetsu queda en `bottom`, encima, y su capa es traslúcida: atenúa también ese renderizador sin tocar Orbital. Medido en fuente: el supervisor no ve ni cambia nada.
- **Bloqueo y capturas.** La capa vive en la ventana del fondo. El bloqueo de sesión es otra superficie por encima de todo, y las capturas de otras superficies (ventanas, hub, lanzador) no incluyen esta capa porque son otras superficies.
- **Movimiento.** El fundido usa `motionStandardMs`, que vale 0 con movimiento reducido: el valor cambia de golpe.
- **Control rápido.** El deslizador de Ajustes (con teclado: flechas, pasos de 5), `qs ipc call cortetsu-wallpaper dim 40` y la acción del lanzador «Atenuar el fondo», que recorre 0, 20, 40, 60 y 80 (`ipc call cortetsu-wallpaper dimStep`).
- **Primera imagen.** El motor de Orbital no avisa de cuándo dibuja. Un vídeo crea su superficie en negro y pinta entre 0,25 y 0,6 s después, así que el fondo fijo se queda 600 ms más antes de retirarse. Mientras tanto Orbital dice «Motor iniciado, aún sin imagen». Un archivo que `ffprobe` no reconoce como vídeo se rechaza sin tocar el fondo anterior, y un motor que sigue vivo sin dibujar se da por fallido a los 15 s. Lo comprueba `test-orbital-first-frame-nested.py` con el motor real y vídeos sintéticos.
- **Si falla.** Un valor fuera de rango o no numérico en `preferences.json` se recorta a 0 a 80 o se ignora. Con «Cortetsu pone el fondo» apagado y sin Orbital no hay capa, porque no hay nada que atenuar.

### Pruebas

`scripts/features/test-wallpaper-dim-runtime.py` con `tests/qml/wallpaper/fixture_WallpaperDim.qml`: sin capa a 0 %, recorte a 80 %, sin entrada, inmediato con movimiento reducido y descarga tras el fundido, en un HOME privado.

## Rotación automática del fondo (F5 W-2)

Ajuste de Ajustes › Fondo y widgets, en la misma página que la atenuación.

`wallpaperRotation`: `off` (por defecto), `15m`, `30m`, `1h`, `3h` o `1d`.

- **Política pura** en `modules/wallpaper/WallpaperRotation.js` (con pruebas en `tests/qml/wallpaper/tst_WallpaperRotation.qml`); el reloj, el estado y el temporizador en `WallpaperRotation.qml`, que `CortetsuWallpapers` crea una sola vez. El gestor sigue teniendo **un fondo común** (`path.txt`), salvo en las pantallas con lista propia (abajo).
- **Fuente.** Las imágenes de la carpeta de fondos (la misma de «Aleatorio»), sin la subcarpeta `clima/`, que pertenece a «Fondo según el clima». Los favoritos de Orbital son proyectos animados, no imágenes, y no se rotan.
- **Orden.** Aleatorio sin repetir hasta agotar la carpeta: la imagen puesta (también si la eligió una persona) cuenta como mostrada, y al agotarse empieza otra ronda sin repetir la que está en pantalla. Con una sola imagen no hace nada.
- **Aplicar.** Llama a `CortetsuWallpapers.apply(path)`: la misma ruta que un cambio manual (`cortetsu-wallpaper-select`, confirmación por `path.txt`, y, con «Esquema según el fondo», `cortetsu-apply-wallpaper-colors`). La regeneración de la paleta cuesta unos segundos por cambio, una vez cada 15 minutos como mínimo; no hay opción propia para saltarla. Quien no quiera que la paleta siga al fondo apaga «Esquema según el fondo» (Ajustes › Temas) o elige un esquema manual, y el demonio de colores también lo respeta.
- **Pausa.** Espera, y rota en cuanto termina la pausa, con el escritorio bloqueado (`Orbital.locked`), el modo juego activo (`GameMode.enabled`), una ventana en pantalla completa en cualquier monitor (`CortetsuHypr.anyFullscreen`, no solo el espacio enfocado), «Cortetsu pone el fondo» apagado («Fondo desactivado»), un fondo animado de Orbital en cualquier salida (`Orbital.anyRunning`, no los rota), «Fondo según el clima» activado o un cambio de fondo en curso. Ajustes muestra «En pausa: motivo» y «N de M fondos mostrados en esta ronda».
- **Imágenes que no sirven.** Antes de pedir el cambio, la rotación carga una miniatura de la candidata: un archivo vacío o dañado no llega nunca a `path.txt` y se descarta para el resto de la ronda. Si el aplicador falla (el ayudante sale con error o vence el plazo), reintenta con la siguiente imagen al instante. Hasta 3 imágenes por comprobación; si se agotan, el reloj sigue vencido y la siguiente comprobación (30 s) lo vuelve a intentar. `cortetsu-wallpaper-select` rechaza además los archivos de 0 bytes. El escritorio nunca se queda en negro: `Wallpaper.qml` ya cae al fondo de Cortetsu si una imagen no carga.
- **Cambio manual.** Elegir un fondo a mano (o «Aleatorio», o escribir `path.txt` con la CLI) reinicia el intervalo.
- **Rutas reales.** `cortetsu-wallpaper-select` escribe `realpath`. Si la carpeta de fondos se alcanza por un enlace simbólico, el escaneo la lista con otro nombre; `CortetsuWallpapers.canonical()` traduce al nombre real (resuelto una vez con `realpath`) para confirmar el cambio y para excluir la imagen actual. Antes, con una carpeta enlazada, la confirmación vencía y el cambio se daba por fallido.
- **Retrocesos del reloj.** Un retroceso menor de 60 s no cambia el fondo; uno mayor cuenta como vencido.
- **Coste.** La lista se prepara una vez por cambio de carpeta y las búsquedas son diccionarios, no `Set`: el `Set` del motor QML tarda unos 30 µs por entrada (20 000 imágenes, 1,3 s), un objeto simple unos 0,3.
- **Estado.** `~/.local/state/cortetsu/wallpaper/rotation.json`: `{played: [rutas de la ronda], last: segundos}`. Es estado, no preferencia: `preferences.json` no se toca al rotar. Un archivo dañado equivale a empezar de cero. Al activar la rotación el reloj arranca entonces (no cambia al instante); al apagarla se olvida.
- **Reloj.** Una comprobación cada 30 s compara hora de pared con `last` (un `Timer` largo no cuenta la suspensión). Solo corre con la rotación activada. Si el reloj retrocede, se considera vencida.
- **Listas.** `wallpaperList` elige de dónde salen: vacío es toda la carpeta, `folder:NOMBRE` una carpeta de primer nivel y `label:NOMBRE` una etiqueta. Ajustes pone etiquetas al fondo que está puesto y lo excluye de todas las listas; ambas cosas viven en `~/.local/state/cortetsu/wallpaper/lists.json` (`modules/wallpaper/WallpaperLists.js`), que no se sobrescribe si está dañado o es de un formato más nuevo. Al cambiar de lista, si el fondo puesto no está en ella, se cambia sin esperar al reloj. Una escena puede traer la suya ([SCENES.md](SCENES.md)). Las de los fondos animados son otras, en la biblioteca de Orbital.
- **Una lista por pantalla.** Ajustes › Pantallas › «Fondo en esta pantalla» da a un monitor su propia lista (`wallpaper.list` en sus excepciones de `screens`); los demás siguen el fondo general. Cambia cuando vence el mismo reloj y con las mismas pausas. Qué imagen le toca a cada uno está en `~/.local/state/cortetsu/wallpaper/screens.json`. Sin imágenes en su lista, o con la rotación apagada, ese monitor muestra el fondo general. Una imagen que no carga se sustituye por otra de su lista. Elegir un fondo a mano cambia el general; la paleta y el bloqueo también siguen al general. La lista nombra carpetas de este equipo, así que no viaja en los perfiles visuales: exportar la quita e importar deja la que haya.
- **Revertir.** Poner `wallpaperRotation` en `off` y/o borrar `rotation.json`; `wallpaperDim` en 0. `git revert` del commit quita todo sin migraciones.

### Pruebas

`tests/qml/wallpaper/tst_WallpaperRotation.qml` (política pura) y `scripts/features/test-wallpaper-rotation-runtime.py` con `fixture_WallpaperRotation.qml` (reloj, archivo, pausas y ronda sin repetir con un doble del aplicador, en un HOME privado). Las listas por pantalla: `tests/test-wallpaper-lists.node.js` y, con dos salidas de verdad, `scripts/features/test-screen-differences-nested.py`.

## Quién eligió el fondo

Ajustes → Fondo dice si lo elegiste tú, la rotación o el clima. Se guarda en
`~/.local/state/cortetsu/wallpaper/choice.json` (`path`, `by`, `sky`, `at`). Un fondo que
llega por la línea de comandos cuenta como tuyo.

«Fondo según el clima» respeta lo que elijas a mano: un cielo que llega durante la hora
siguiente, o el primero que se conoce después de elegir, se da por visto y no cambia nada.
El siguiente cambio de cielo sí pone el suyo. Reiniciar el shell no lo olvida. Encender la
función sí: es pedir el fondo del cielo de ahora.

## Por qué está en pausa un fondo animado

El supervisor lleva todas las causas a la vez: pantalla apagada, bloqueo, batería, modo
juego, contexto y vuelta de la suspensión. Ajustes y la biblioteca dicen «Pausado por
bloqueo, modo juego». Desbloquear durante una partida deja la pausa del juego; quitar la
última causa lo reanuda una vez. Si el shell no sabe si la sesión está bloqueada, se
mantiene lo último que supo.

El modo juego pausa los fondos de todas las pantallas aunque no haya un contexto activo.
`pauseReason` sigue siendo la causa principal y `pauseReasons` es la lista entera.
