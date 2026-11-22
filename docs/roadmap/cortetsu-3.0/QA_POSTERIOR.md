# QA posterior de la ola de construcción 3.0

## Estado a 2026-11-20 (instalado `78f79170`)

Las olas 3.0 están compiladas, probadas en una generación de prueba e
instaladas. Lo que sigue en este documento es la lista original; esta tabla
dice qué parte ya cubren pruebas automáticas y qué queda para la sesión
real.

| Área | Cubierto por pruebas automáticas | Queda para la sesión real |
| --- | --- | --- |
| Contextos | `test-context-model.node.js`, `test-cortetsu-contexts-runtime.py` (activar, deshacer, cambio con DND asíncrono, coordinador, reinicio, exportar/importar) | DND y modo juego con sus helpers reales. Perfil de energía real hecho el 2026-11-20 en `78f79170`: Batería pasó balanced → power-saver con power-profiles-daemon y al salir restauró balanced; `cortetsu-power-auto` (solo actúa en transiciones AC↔batería) no intervino. El coordinador de políticas no reclamaba `power`, así que no hubo ajuste conservado |
| Orbital | `cargo test` (pausa por contexto), `test-orbital-playback-colours-runtime.py`, `test-cortetsu-wallpaper-orbital-runtime.py` | Reproducción, ownership, GPU, energía y suspensión (sección Orbital) |
| Hub | `test-cortetsu-hub-islands-runtime.py` (6 órdenes × repartido/esquinas, separación), migración de `mirrored` en la prueba de Ajustes | Popouts anclados a su isla y «Mover el Hub» con un orden no clásico |
| Vista general | `test-overview-keys.node.js` (dígitos y modificadores); `hyprctl binds -j` del 2026-11-20: Alt+dígito solo (máscara 8) no está asignado, solo Super+Alt (72) y Super+Ctrl+Alt (76) | Probar Alt+dígito con la vista abierta |
| Dashboard | `test-cortetsu-dashboard-dismiss-runtime.py` (marco fijo; captura revisada con la fila de controles; flechas dentro de los controles rápidos, Tab y Escape desde ellos) | — |
| OSD | `tst_MiniSlider.qml` (multimedia), `test-cortetsu-osd-focus.sh` | Pausar y reanudar con las teclas multimedia reales |
| Centro de control | `test-cortetsu-quick-settings-runtime.py` (alto < 700 px, mosaicos) | — |
| Ajustes | `test-cortetsu-settings-runtime.py` (en el gate; búsqueda que enfoca el control que habilita, fuentes no instaladas, widgets que sustituyen al reloj), contraste WCAG en 3 temas × 6 condiciones | — |
| Sesión, bloqueo, inactividad, modo juego, editor de atajos | `test-cortetsu-session-runtime.py` en el gate; `nested-regressions.py` (Hyprland anidado) | Física: suspensión real, PAM con contraseña real |
| `preferences.json` dañado | Escenario `damagedPreferences` de la prueba de Ajustes (copia exacta, valores por defecto, aviso, archivo nuevo al cambiar) | — |
| Diseño | `qml-design-lint.py --strict` en todo el shell (0 hallazgos) | Revisión visual en 1920×1080 a 144 Hz y en HDMI |

## Orbital Steam: escenarios añadidos, sin ejecutar

- Compilar el helper y ejecutar sus pruebas unitarias cuando se autorice QA.
- Steam principal, symlinks, Flatpak, bibliotecas adicionales, VDF antiguo y
  moderno, escapes y archivo malformado; discos desconectados y duplicados.
- project.json ausente, corrupto, sobredimensionado, FIFO y archivo no regular;
  preview fuera del proyecto, symlink, nombre con espacios y caracteres URL.
- Límites de catálogo: errores visibles y truncado explícito; ningún escaneo
  recursivo de disco ni ejecución del contenido.
- Bundle con cortetsu-orbital, helper ausente, salida inválida, error y reintento.
- QML: apertura/cierre/retorno, Tab, Enter, Escape, foco visible, búsqueda sin
  resultados, filtros, portadas fallidas, texto largo y catálogo grande.
- Ink/Washi/Kurogane, escala fraccional, pantalla estrecha y ausencia de overflow.
- Regresión del apply estático, ACK y pipeline de colores; abrir Steam no aplica
  fondos ni cambia paletas. La instalación activa debe seguir intacta.
- Antes de certificar reproducción futura: ownership por salida, conflicto
  externo, crash, fallback, lock duplicado, reconexión, orientación, reanudación,
  widgets/input, Scene/Video/Web y propiedades reales del motor.
- Antes de certificar políticas futuras: batería/AC, juegos fullscreen,
  maximización, bloqueo, suspensión e inactividad; medir GPU/CPU/VRAM y consumo
  por backend. No inferir ahorro desde la configuración de FPS.
- Antes de certificar persistencia futura: migración, corrupción, playlists,
  perfiles, rutas desaparecidas, importación/exportación y rollback de generación.

## Fases 4, 5 y 6 (2026-11-19): escenarios sin ejecutar

- qmllint de `WallpaperSection.qml`, `ThemeGeometrySection.qml`,
  `ContextsSection.qml` y `CortetsuConfig.qml` (`qsTranslate` y la
  `FileView` `recovery` en un `QtObject` singleton).
- Ajustes → Fondo → Fondos animados: sin supervisor, «Consultar» lo arranca;
  con él, una fila por pantalla con Activo/En pausa/Error/Fondo estático;
  Detener y Restaurar anterior actúan solo sobre esa pantalla.
- Fuentes: una familia inexistente se rechaza con el aviso y no cambia el
  token; una instalada se aplica; vacío vuelve al valor del tema.
- Contextos: «Separación del Hub» en un contexto propio; Gaming deja el Hub
  compacto y al salir vuelve la separación anterior.
- `preferences.json` con JSON roto, con `[]` y con `null`: arranca con los
  valores por defecto, avisa, deja `preferences.json.damaged` con el contenido
  exacto y el siguiente cambio escribe un archivo nuevo. Un archivo válido no
  crea `.damaged`. Un segundo arranque roto reemplaza la copia anterior.
- `scripts/verification/ipc-inventory.py --check` en la QA estática: falla si
  `docs/IPC.md` no coincide con el código.

## Fase 3 (2026-11-19): escenarios sin ejecutar

- qmllint de `CortetsuBottomHubView.qml`, `BottomHub.qml`,
  `CortetsuConfig.qml`, `BottomHubSection.qml`, `osd/Wrapper.qml`,
  `osd/MiniSlider.qml` y `osd/FullContent.qml`.
- Hub, separación Compacta/Normal/Amplia en los 8 anclajes y en lateral: la
  máscara de entrada sigue a las islas, sin solapes y con el carril de apps
  dentro de su máximo. Sin bucles de bindings en el journal al cambiar.
- Hub, orden de las islas (sustituye al «orden invertido», 2026-11-20): las
  6 permutaciones en repartido y en ambas esquinas están cubiertas por
  `test-cortetsu-hub-islands-runtime.py` (posición, orden, sin solapes,
  dentro del borde) y la migración de `mirrored` por la prueba de Ajustes.
  Pendiente en sesión: popouts anclados a su isla en cada orden, la
  inclinación hacia el popout y «Mover el Hub» con un orden no clásico.
- OSD multimedia: pausar y reanudar con las teclas multimedia y desde otra
  app muestran «En pausa»/«Reproduciendo» con el título; cambiar de
  reproductor activo no lo muestra; con el OSD completo abierto, no aparece;
  pista nueva: aparece el aviso y también el OSD si el estado cambió (aceptado).
- Centro de control: mosaico «Contextos» abre Ajustes → Contextos; con un
  contexto activo muestra su nombre y al pulsar lo desactiva; con error en
  `contexts.json`, aviso.
- Ascended (bloqueo), Monster (fallo) y Cosmic (ingreso) sin cambios: ver
  que siguen igual tras esta ola.

## Fase 2 (2026-11-19): escenarios sin ejecutar

- qmllint de `modules/overview/Content.qml`, `modules/dashboard/Dash.qml` y
  `DashQuickControls.qml` (claves calculadas `[PowerProfile.X]` en un objeto
  JS, importación de `Quickshell.Services.UPower`).
- Vista general: 1–9/0 abren el espacio de la pantalla correcta en eDP-1 y
  HDMI-A-1; Alt+dígito mueve la ventana seleccionada sin cerrar la vista y la
  tarjeta cambia de espacio; con el filtro abierto los dígitos se escriben en
  él; Ctrl/Mayús/Super+dígito no hacen nada. Comprobar que Hyprland no se
  queda Alt+dígito antes que la capa (foco exclusivo).
- Dashboard → Inicio: No molestar, modo juego (Aplicando…, recuperación),
  perfil de energía en ciclo (sin «Rendimiento» si el daemon no lo ofrece) y
  «Salir de X» solo con un contexto activo. Que la fila no empuje la hora ni
  las letras sincronizadas fuera del marco de 580 px; Ink, Washi y Kurogane;
  foco con Tab sin romper el ciclo de pestañas del dashboard.

## Contextos: escenarios sin ejecutar

Construcción del 2026-11-19 sobre `09980b73`. Nada se compiló ni se ejecutó.
Ver [CONTEXTS](../../CONTEXTS.md).

Estático:

- qmllint de `services/CortetsuContexts.qml`, `ContextsSection.qml`,
  `PageRegistry.qml`, `SettingsController.qml`, `Actions.qml`, `Orbital.qml`,
  `SteamPlayback.qml`. Comprobar en particular: `ShellState.shellRoot` desde
  `services/`, `PowerProfiles`/`PowerProfile` importados de
  `Quickshell.Services.UPower`, `FileView` sin `path` inicial (exportar e
  importar), `IpcHandler` con funciones `list`/`active`, y
  `SettingChoiceChips` con valores `true`/`false`/`"keep"` en `ScriptModel`
  con `objectProp: "value"`.
- `cargo build`/`cargo test` del runtime con el campo `hold`; añadir una
  prueba de `tick` que pause con `context` y reanude al quitarlo.
- Prueba unitaria JS de `ContextModel.js` (escribirla en QA): `plan` omite
  claves iguales y dominios ocupados, `undo` respeta cambios del usuario,
  `parseState` descarta claves desconocidas, ids repetidos y versión 2,
  `importText` rechaza `kind` ajeno.
- Las pruebas de cadenas que cuentan páginas de Ajustes o acciones del
  Launcher fallarán por la página y las acciones nuevas: sustituirlas por
  pruebas de comportamiento, no reescribirlas para que pasen.

Anidado (primer WS libre de eDP-1):

- Activar cada contexto incluido y comprobar `preferences.json`, DND,
  `cortetsu-gamemode status`, `powerprofilesctl get` y `contexts.json`.
- Desactivar: vuelven solo los valores cambiados; un ajuste cambiado a mano
  durante el contexto se conserva.
- Gaming → Batería directamente: DND y modo juego vuelven a su valor previo
  aunque los helpers tarden; Batería no hereda nada de Gaming.
- Con el dominio `gamemode` o `power` del coordinador activo: el ajuste queda
  omitido y lo dice la fila y el aviso.
- Recarga del shell con un contexto activo: sigue activo, `Orbital.hold` se
  recupera y Desactivar restaura.
- `contexts.json` roto o `version: 2`: error visible, archivo intacto hasta
  el primer cambio.
- Duplicar, renombrar, editar valores, eliminar activo, exportar sobre un
  archivo existente (pide confirmación), importar un archivo con claves
  extra (se descartan) y uno que no es un contexto.
- Launcher: «Contexto: X» y «Salir de X»; IPC `contexts list|activate|deactivate`.
- Orbital con fondo animado y Gaming: pausa con «El contexto activo mantiene
  el fondo estático», reanuda al desactivar; con varios monitores, todos.

Física (con Dilan presente):

- Batería con el perfil de ahorro real; medir, no afirmar ahorro.
- Gaming con un juego en pantalla completa junto al modo juego automático.

## Orbital reproducción: escenarios sin ejecutar

Construcción del 2026-11-17 sobre `17021636`. Nada de esto se compiló ni se
ejecutó. Hacerlo **en una sesión anidada o en un WS libre** (ver memoria del
proyecto) salvo la sección física.

Estático y unidades:

- `cargo build` y `cargo test` del runtime: las 6 pruebas de
  `orbital_session.rs` y las del catálogo. Clippy sin avisos nuevos.
- qmllint de `services/Orbital.qml`, `SteamPlayback.qml`, `SteamLibrary.qml`,
  `Background.qml`, `Content.qml`, `Actions.qml`, `FullContent.qml`,
  `WallpaperSection.qml` y `OrbitalField.qml`.
- `cortetsu-orbital session` con stdin manual en un Hyprland anidado: snapshot
  inicial, `inspect` de Scene/Video/Web/Image/roto, `apply` con monitor
  inexistente, JSON inválido, línea > 64 KiB y EOF (debe salir y matar hijos).
- Segundo supervisor con el lock tomado: error claro, sin tocar el primero.

Ownership y transición (anidado, dos salidas virtuales):

- Aplicar Scene en una salida: `preparing` → acuse `covered` → proceso →
  superficie mapeada → `applying` → `revealed` → `active`. Ningún «Activo»
  antes de la superficie; la otra salida no cambia.
- Cambiar de Scene a Video en la misma salida: nunca dos PIDs propios mapeados a
  la vez (`hyprctl layers -j` en bucle durante la transición).
- Propietario externo: lanzar `linux-wallpaperengine` o `swww` a mano en la
  capa `background`; Aplicar debe dar `foreign-owner` sin tocar ese proceso.
- Motor que no mapea (monitor mal escrito o assets ausentes): `transition-timeout`
  a los 15 s, cubierta estática y stderr visible.
- `kill -9` del motor activo: dos reinicios en 120 s, al tercero error y fondo
  estático. Con `unshare` o PID propio; **nunca** `pkill` global.
- `kill -9` del supervisor: el motor muere por `PDEATHSIG`; Quickshell
  reintenta dos veces y luego muestra el error.
- Recarga del shell: el motor muere con stdin, y al volver se restaura si
  `restoreOnStart`.
- Desconectar y reconectar una salida; desactivarla con `hyprctl keyword monitor`;
  cambiar escala y orientación.
- Detener: cubierta, motor fuera y, con el fondo estático desactivado en
  Ajustes, la cubierta desaparece tras el acuse.
- Restaurar anterior tras dos aplicaciones distintas.
- Aplicar un fondo estático desde Orbital con un animado activo: solo se detiene
  el animado de ese monitor.

Energía y GPU (sesión física, con Dilan presente):

- Política integrada: `nvidia-smi` y `/sys/bus/pci/devices/0000:01:00.0/power/runtime_status`
  deben seguir en `suspended` durante Scene y Video. Comparar con «GPU del sistema».
- Batería/AC con `pauseOnBattery`, DPMS apagado/encendido, pantalla completa de un
  juego, suspensión y reanudación (una vez; ver memoria NVIDIA).
- Medir CPU, GPU, VRAM y consumo a 15/30/60 FPS por tipo. No se afirma ahorro.

Interfaz:

- Estados visibles: Preparando, Aplicando, Activo, Detenido, En pausa (con
  motivo), Error (con código y stderr) e Incompatible (Web, Image, roto).
- Teclado y foco en todos los controles nuevos; texto largo de propiedades con
  HTML del autor; combos con 32+ opciones; lista de rotación con 100 entradas.
- Ink, Washi y Kurogane; escala fraccional; panel estrecho sin desbordes.
- Launcher «Fondos animados de Steam», Ajustes → Fondo y Ajustes rápidos
  abren la biblioteca Steam, también con Orbital ya abierto.
- Bloqueo de pantalla con fondo animado: imagen estática, sin parpadeo.
- Widgets del escritorio y visualizador visibles sobre el fondo animado, con
  `cortetsu-background` en la capa `bottom` también sin Orbital.

Persistencia:

- `orbital.json` ausente, corrupto, versión 2 y campo desconocido: el supervisor
  se detiene con el error y el archivo queda intacto.
- Ruta de Workshop borrada con restauración pendiente: error `restore`, fondo
  estático.
- Playlists, perfiles, colecciones y carpetas adicionales sobreviven a la recarga.
- Rollback de generación con `orbital.json` presente: la generación anterior lo
  ignora y conserva su fondo estático.

Revisión estática de esta entrega: ver el informe final de la misión. Las
dos pasadas Thermos se hicieron en línea, en secuencia y sin subagentes, por
preferencia registrada de Dilan; no son revisiones independientes.

Estado: **pendiente de autorización**. Nada de esta lista se ejecutó en las
dos olas del 2026-11-16 (ola 1: `aefc805b` a `df78aae0`; ola 2: `d574fa85` a
`35c5bdef`, más su documentación). La ola 2 está en la sección 9.
Este archivo no contiene resultados: es el orden y el alcance de la misión
`QA INTEGRAL 3.0`.

Regla para esa misión: un fallo se corrige en ella, con prueba que falle
antes y pase después. No se reescribe una prueba para que pase sin que el
comportamiento cambie.

## 0. Antes de nada

```bash
git -C ~/Documentos/GitHub/Cortetsu status --short   # .codebase-memory/ es ajeno
git -C ~/Documentos/GitHub/Cortetsu log --oneline 6299f21f..HEAD
quickshell --version; qmake6 --version | tail -1; hyprctl version | head -1
```

## 1. Estático (sin abrir el shell)

| Orden | Comando | Qué busca |
| --- | --- | --- |
| 1 | `/usr/lib/qt6/bin/qmllint` sobre los QML tocados (lista en §6) | tipos, imports, propiedades inexistentes |
| 2 | `./scripts/cortetsu theme check` | tokens generados al día; no se tocó la fuente de tokens |
| 3 | `python3 scripts/verification/qml-inventory.py --check docs/roadmap/cortetsu-3.0/qml-inventory.md` | inventario al día |
| 4 | linter de diseño (el que usa `build-regressions.sh`) | `layout-nested-surface`, literales de color |

## 2. QML aislado

```bash
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/tests/qml/surfaces/tst_MiniSlider.qml
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/tests/qml/polkit/tst_PolkitDialog.qml
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/tests/qml/components
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input cortetsu/tests/qml/focus
```

Pruebas nuevas que faltan (escribirlas en QA, no antes):

| Pieza | Prueba de comportamiento |
| --- | --- |
| `MiniSlider` kind `profile` | nombre e icono por perfil; sin barra; `available` siempre |
| `osd/Wrapper` | un cambio de perfil antes de 3 s no se anuncia; después sí, solo en la pantalla activa; con el centro de control abierto no sale el mini OSD |
| `osd/FullContent` + `LevelRow` | silenciar desde el botón; lista de dispositivos plegada al abrir y al cerrar; perfil leído de vuelta (un rechazo deja la pestaña anterior) |
| `sidebar/Content` | agrupación: orden de llegada entre grupos y dentro; cabecera solo en el primero; contador; búsqueda con más de 8 entradas; quitar una entrada llama a `cortetsu-notifications dismiss <id>` |
| `launcher/services/Apps` | `browse("home")`: favoritas, recientes por orden, resto; categoría vacía no aparece; archivo de recientes ausente, corrupto, con no-cadenas o con más de 12 |
| `launcher/Content` | Ctrl+←/→ cambia de categoría solo con la búsqueda vacía; cerrar vuelve a «Inicio» |
| `session/Content` | cuenta atrás 4→1 en la fila; Escape desarma sin cerrar; segundo Escape cierra |
| `PolkitDialog` | aviso de Bloq Mayús solo con `canRespond`; «Comprobando…» entre envío y respuesta |
| `CortetsuEqualizer` | sin nodo no lanza procesos; con nodo, payload de `pw-cli` exacto; ±12 dB; preamp = −máx(ganancias positivas); apagado = 0 dB; reaplica al volver el nodo |
| `SettingSliderRow` `mutable` | el botón alterna el silencio del stream aunque el deslizador esté deshabilitado |
| `settings/Content.revealSetting` | una búsqueda que apunta a una fila dentro de un grupo plegado lo abre |
| `DashGauge` | `available: false` dibuja «Sin lectura» y ningún porcentaje |

## 3. Pruebas existentes que dependen de lo cambiado

Muchas son comprobaciones de cadenas (hallazgo H-24). Las que fallen por un
texto movido se sustituyen por una prueba de comportamiento, no se amplían.

| Área | Archivos |
| --- | --- |
| Centro de control | `test-cortetsu-quick-settings-runtime.py` (en el gate; usa `quickWifi`, `quickMicrophone`, `quickEnergy`, que se conservaron), `test-cortetsu-wave4-quick-settings-osd.py` y `test-osd-host.py` (**fallarán**: buscan `CortetsuInkLabel`, «Controles», «Niveles» y la nota de energía, que ya no existen), `test-cortetsu-osd*.py`, `test-cortetsu-power.py`, `test-cortetsu-static-brand-surfaces.py`, `test-cortetsu-native-design-system.py`, `test-cortetsu-native-popups.py`, evals homónimos |
| OSD transitorio | `tests/qml/surfaces/tst_MiniSlider.qml`, `test-cortetsu-osd-focus.sh`, `render-cortetsu-theme-surfaces.py` |
| Notificaciones | `test-cortetsu-native-notification-center.py`, `test-cortetsu-quality.py`, `eval-cortetsu-native-notification-center.py` |
| Energía | `test-cortetsu-power.py`, `test-cortetsu-hub-controls-runtime.py`, `test-cortetsu-progress-bar.py`, `test-stable-interaction-bounds.py`, `test-cortetsu-ink-material.py`, `test-cortetsu-native-popups.py` |
| Sesión | `test-cortetsu-session-host.py`, `test-cortetsu-session-runtime.py`, `test-session-host.py` |
| Polkit | `tests/qml/polkit/tst_PolkitDialog.qml`, `tests/realm/polkit-preview.qml` |
| Launcher | `test-launcher-focus-runtime-contract.py`, `test-cortetsu-launcher-identity.py`, `test-launcher-process-scope.py`, `test-retained-overlay-wiring.py`, `scripts/integration/test-launcher-dismiss.py`, `test-cortetsu-launcher-apps-runtime.py` (ya fallaba antes de la ola) |
| Toasts | `test-cortetsu-toasts.py`, `test-cortetsu-notice-cards-runtime.py` |
| Dashboard | `test-cortetsu-dashboard-typography.py`, `test-dashboard-host.py`, `cortetsu/tests/test-regional.py` |
| Controles | `tests/qml/components/tst_AccessibleControls.qml`, `tests/qml/focus/tst_DisabledControlFocus.qml` |
| Arranque | `test-cortetsu-config.py`, `tst_SpectrumLifecycle.qml` y el inventario de procesos de arranque de `build-regressions.sh`: `ServiceLoader` instancia ahora `CortetsuEqualizer` (sin nodo no lanza nada) |

## 4. Gates completos

```bash
./scripts/cortetsu test
./scripts/build-regressions.sh          # sobre un runtime preparado en un directorio temporal
```

## 5. Anidado (Hyprland en el primer WS libre de eDP-1)

| Escenario | Prueba |
| --- | --- |
| Centro de control con el Hub en los 8 anclajes | abrir, plegar/desplegar dispositivos, cerrar por Escape y clic fuera |
| OSD de perfil | cambiar el perfil desde el popout y desde Ajustes; un solo OSD |
| Launcher | categorías con apps reales; recientes tras lanzar; Ctrl+←/→; `test-launcher-dismiss.py` |
| Notificaciones | ráfaga de 3 apps; agrupación; quitar del historial |
| Sesión | confirmación, cuenta atrás, Escape doble (sin ejecutar la acción) |
| Polkit | `AuthFlow` falso (memoria: contraseñas reales bloquean la cuenta 10 min) |
| Ecualizador | PipeWire en un `XDG_RUNTIME_DIR` aislado con `cortetsu-eq.conf`; `pw-dump` antes y después de cada ajuste |

## 6. Sesión física (solo con Dilan presente)

- Tres temas (Ink, Washi, Kurogane) por superficie tocada; capturas solo de
  espacios vacíos.
- `eDP-1` + `HDMI-A-1`, escala 1.25.
- Perfil de energía real con `power-profiles-daemon` (activo hoy; sin él, la
  barra de perfiles queda sin selección: comprobar que no promete nada).
- Ecualizador: instalar el `.conf`, reiniciar PipeWire, elegir la salida,
  medir que el preamp evita la saturación, quitarlo. Comprobar si la ruta HDMI
  despierta la RTX 3050.
- `cortetsu shell logs 200` sin `TypeError`, `ReferenceError`, `Binding loop`,
  `Unable to assign`, `is not a type`.
- Recarga suave: no se añadieron *inline components* (`LevelRow` es un
  archivo propio); `cortetsu shell reload` debería bastar. Verificarlo.

## 7. Rendimiento

- PSS en reposo y CPU a 60 s antes/después (línea base: fase 4, 417–423 MiB
  en arranque limpio).
- Apertura del centro de control y del launcher (primer fotograma).
- Que el ecualizador sin nodo no lance procesos y con nodo lance uno por cambio.

## 8. Instalación y rollback

```bash
./scripts/cortetsu install     # solo tras 1–7 en verde
cortetsu status; cortetsu doctor; cortetsu audit
cortetsu rollback && cortetsu shell restart    # ensayo de vuelta atrás
```

## QML tocados en la ola

`components/CortetsuActionTile.qml`, `components/CortetsuInkLabel.qml` (borrado),
`modules/osd/{FullContent,LevelRow,MiniSlider,Wrapper}.qml`,
`modules/sidebar/Content.qml`, `modules/launcher/{Content,ContentList,AppList}.qml`,
`modules/launcher/services/Apps.qml`, `modules/bar/popouts/{CortetsuBatteryPopup,CortetsuDetachedPopup,CortetsuWindowInfoPopup}.qml`,
`base/modules/bar/popouts/Content.qml`, `modules/session/Content.qml`,
`modules/SessionHost.qml`, `modules/polkit/PolkitDialog.qml`,
`modules/settings/{Content.qml,controls/SettingRow.qml,controls/SettingSliderRow.qml,sections/AudioSection.qml,sections/PowerSection.qml}`,
`modules/overview/Content.qml`, `modules/dashboard/{Dash,DashGauge}.qml`,
`modules/utilities/toasts/ToastItem.qml`, `modules/ServiceLoader.qml`,
`modules/CortetsuConfig.qml`, `services/CortetsuEqualizer.qml`.

## 9. Segunda ola (`d574fa85` a `35c5bdef`)

### 9.1 Estático

- `qmllint` sobre todo lo que lista `git diff --name-only 3b4e7c2f..HEAD -- '*.qml'`.
  Puntos con más riesgo de no compilar: importación cualificada
  `import "../settings" as SettingsModule` en `osd/FullContent.qml` (singleton
  por directorio con calificador); `Binding { restoreMode: Binding.RestoreNone }`
  en `desktop/Editor.qml`; `ScriptModel` de cadenas en
  `desktop/{DesktopWidgetLayer,Editor}.qml`; `QtObject` (`ServiceUse`) como
  hijo de `ColumnLayout`; `font.features` en `DesktopWidget.qml`;
  `property string state` en `cheatsheet/Content.qml` (mismo patrón que
  `ShortcutsSection.qml`); `Keys.onShortcutOverride` en campos de búsqueda.
- `python3 scripts/verification/qml-inventory.py --check docs/roadmap/cortetsu-3.0/qml-inventory.md`
  y `python3 scripts/verification/qml-coverage.py` (sale 1 si queda un archivo sin familia).
- `cargo check` del runtime de escritorio por el cambio de textos de `recorder.rs`.

### 9.2 Pruebas existentes que fallarán y deben sustituirse por pruebas de comportamiento

| Prueba | Por qué falla |
| --- | --- |
| `scripts/features/test-cortetsu-config.py` | Lee `background/DesktopClock.qml`, `bar/components/{Clock,StatusIcons}.qml`, `utils/{SysInfo,CortetsuUtils}.qml`, `services/UsageFmt.qml`, borrados |
| `cortetsu/tests/test-regional.py` | Lee `background/DesktopClock.qml` |
| `cortetsu/tests/test-runtime-contract.py` | Nombra `utils/NetworkConnection.qml` |
| `scripts/features/test-cortetsu-settings-runtime.py` | Monta `DesktopClock` y busca las filas del reloj en Fondo, que pasan a Ajustes → Widgets |
| `scripts/features/test-cortetsu-screen-state.py` | Su lista fija de siete banderas retenidas; ahora son nueve (`cheatsheet`, `desktopWidgets`) |
| `scripts/features/test-cortetsu-power.py`, `test-bottom-hub-v3.py` | Nombran `StatusIcons` o el reloj de escritorio |
| Pruebas de equivalencia del grabador | El runtime de Rust y el de referencia en Python cambiaron igual sus textos; comprobar que la equivalencia compara lo mismo |
| Inventario de procesos de arranque de `build-regressions.sh` | Procesos nuevos solo a demanda: `cortetsu:cheatsheet-keybind-list`, `cortetsu:launcher-file-search`, `cortetsu:settings-doctor`; `cortetsu:spectrum` ahora con `-p` |

### 9.3 Pruebas nuevas que faltan (escribirlas en QA)

| Pieza | Comportamiento |
| --- | --- |
| `desktop/DesktopLayout.js` | `rectFor` con `cx = 0` y `1`; área con el Hub en cada borde; `snap` a borde, centro y otro widget, y a rejilla sin guía; `sanitiseList` con basura, duplicados y más de 24; `legacyClock` por posición |
| `services/DesktopWidgets.qml` | `add` respeta `available` y el máximo; `placeAt` guarda el centro y el monitor; deshacer/rehacer; `ownerScreen` con monitor ausente; `beginSession` conserva una selección válida |
| `desktop/Editor.qml` | Clic sin arrastre no mueve; arrastre con guías; flechas, + y −, Supr; selección de otro monitor ignorada; Escape guarda y sale |
| `desktop/DesktopWidget.qml` | «Leyendo…» antes de la primera muestra; GPU en reposo; batería ausente; sin reproductor; nota vacía; filas de Sistema y Red **no** recreadas tras una muestra (contador en `Component.onCompleted`) |
| `desktop/DesktopWidgetLayer.qml` + `ServiceUse` | Consumidores 0 con una ventana en mosaico; 1 por servicio con el escritorio vacío; liberados al destruir |
| `CortetsuConfig` | Migración: `desktopClockEnabled: true` sin `desktopWidgets` crea un reloj en su posición; con lista vacía, no |
| `services/NightLight.js` | `inRange` con rango que cruza medianoche y rango vacío; `nextBoundary` el mismo día y el siguiente |
| `services/DisplayCalibration.qml` | Horario enciende y apaga; un cambio manual se mantiene hasta el siguiente límite y luego sigue el horario |
| `services/EqResponse.js` | Plano = 0 dB; una banda +6 → pico ≈ 6 dB; 64 y 125 Hz a +6 → pico > 6 dB; preamp nunca positivo; `linear(-6) ≈ 0.501` |
| `services/CortetsuEqualizer.qml` | Payload `"eq_preamp:Gain 1"` lineal con grafo 2; `"eq_preamp:Gain"` en dB sin la propiedad; nada antes de `node.ready` |
| `services/CortetsuSpectrum.qml` | Sin `visualiserEnabled` no escribe ni lanza; con él escribe el archivo y lanza `cava -p`; cambiar las barras relanza |
| `cheatsheet/Content.qml` + `Columns.js` | Agrupa, filtra, reparte en columnas; Escape con texto vacía sin cerrar; error del ayudante |
| `launcher/services/Files.qml` | Menos de dos letras no busca; espera 180 ms; consulta cambiada en curso relanza; respuesta vieja descartada; código ≠ 0/1 = «no disponible»; filtra ocultos y fuera de HOME |
| `services/Notifs.qml` | App silenciada: sin emergente y en historial; crítica de app silenciada: con emergente |
| `clipboard/Content.qml` | Limpiar arma, se desarma a los 4 s, borra al segundo clic y conserva los fijados |
| `overview/Content.qml` | `/` y Ctrl+F abren el filtro; F sola sigue alternando flotante |
| `settings/sections/DiagnosticsSection.qml` | Informe con avisos y errores; salida vacía con código; repetir |

### 9.4 Anidado

| Escenario | Prueba |
| --- | --- |
| Editor del escritorio | Abrir por IPC `desktopWidgets open`; añadir los nueve tipos; arrastrar; Hub en los ocho anclajes (el área y el panel cambian de lado); dos salidas con «Llevar a» |
| Hoja de atajos | `hyprctl reload`; SUPER+F1 abre y cierra; con pantalla completa |
| Centro de control | Pliegue con flujos reales (`pw-play` en el `XDG_RUNTIME_DIR` aislado); lo que suena con un reproductor MPRIS de prueba; mosaico de captura abre el selector tras cerrar |
| Luz nocturna | Con `hyprsunset` en la sesión anidada: horario con el reloj desplazado (`faketime` o cambio de las horas) |
| Lanzador | `>files` con un doble de `plocate` delante en `PATH=<doble>:/usr/bin:/bin` (patrón de los arneses; memoria: no conservar el `PATH` del usuario) que imprime rutas fijas, tarda y sale con 0, 1 y 2 |
| Notificaciones | `notify-send -a App` silenciada y crítica |

### 9.5 Sesión física (con Dilan presente)

- Widgets sobre los tres temas, `eDP-1` y `HDMI-A-1` a escala 1.25;
  desconectar el HDMI con widgets en él y reconectarlo.
- Medidor de nivel del dashboard con música real.
- Ecualizador: **volver a copiar** `cortetsu-eq.conf` (grafo 2), reiniciar
  PipeWire, `pw-dump` del nodo `cortetsu_eq` (dos entradas y dos salidas, no
  dieciséis), escuchar la curva «Graves» sin saturación.
- Biblioteca de componentes en Ink, Washi y Kurogane.
- `cortetsu shell logs 200` limpio tras abrir cada superficie nueva.

### 9.6 Rendimiento (medir, no se afirma nada)

- PSS y CPU en reposo con 0, 3 y 9 widgets a la vista y tapados.
- Frecuencia de `PwNodePeakMonitor.peaks` y CPU del dashboard con música.
- Latencia de `>files` con la base real (`plocate.db` de ~1,4 GB en este equipo).
- Primer fotograma de la hoja de atajos con 119 atajos.

### 9.7 Instalación

- `config/hypr-user.lua` gana `SUPER + F1`: tras `cortetsu install`, hace
  falta `hyprctl reload` (memoria: install no recarga Hyprland).
- Preferencias nuevas: `desktopWidgets`, `displayCalibration.schedule`,
  `mutedNotificationApps`. Probar la migración del reloj con una copia de
  `preferences.json` real, no la viva.

### QML y JS tocados en la ola 2

`components/ScreenState.qml`, `base/modules/bar/popouts/Content.qml`,
`modules/{CheatsheetController,CortetsuConfig,CortetsuRecorder,CortetsuRegional,CortetsuScreenState,DesktopWidgetsController,RetainedSurfacesHost}.qml`,
`modules/SurfaceRegistry.js`, `modules/background/{Background,Visualiser}.qml`,
`modules/bar/popouts/Cortetsu{Keyboard,LockStatus}Popup.qml`,
`modules/cheatsheet/{Columns.js,Content.qml,Wrapper.qml}`,
`modules/clipboard/{ClipboardItem,Content}.qml`,
`modules/dashboard/{DashLevelMeter,DashMediaPlayer}.qml`,
`modules/desktop/{DesktopLayout.js,DesktopWidget,DesktopWidgetLayer,Editor,EditorWrapper,ServiceUse}.qml`,
`modules/keyboards/{KeyCap,KeyCaps}.qml`,
`modules/launcher/{AppList,ContentList}.qml`, `modules/launcher/services/{Actions,Files}.qml`,
`modules/osd/FullContent.qml`, `modules/overview/Content.qml`,
`modules/screenshare/ScreenSharePanel.qml`,
`modules/settings/{PageRegistry,SettingsController}.qml`,
`modules/settings/bluetooth/DeviceDetailPanel.qml`, `modules/settings/controls/EqCurve.qml`,
`modules/settings/display/DisplayColour.qml`,
`modules/settings/sections/{AudioSection,ComponentGallerySection,DiagnosticsSection,NotificationsSection,RecordingsSection,ShortcutsSection,WallpaperSection,WidgetsSection}.qml`,
`modules/sidebar/Content.qml`, `modules/wallpaper/WallpaperTile.qml`,
`services/{CortetsuEqualizer,CortetsuSpectrum,DesktopWidgets,DisplayCalibration,Notifs,Weather}.qml`,
`services/{EqResponse,NightLight}.js`, `shell.qml`.


## Cierre Premium sobria: comprobaciones de sesión física

- Mini OSD: subir/bajar volumen y brillo con las teclas en cada monitor; la
  cápsula aparece arriba al centro del monitor activo (brillo: el de su
  salida), una ráfaga renueva la misma cápsula, sin robar el foco.
- OSD de medios: pausar, reanudar y cambiar de pista en un reproductor con
  carátula; un solo aviso por cambio.
- Bandeja: Spotify (icono en `/opt/spotify/icons`) y las apps de Chrome se
  ven sin damero.
- Bloqueo: `loginctl lock-session`, escribir al instante, fallo (Monster),
  éxito (Cosmic) con la contraseña real; música y avisos en las alas.
- Centro de notificaciones con `showOnHover` activo: abrirlo desde el borde
  derecho a media altura; el cierre por puntero sigue la ventana, no el panel.

## Seguimiento del 22 de noviembre de 2026

| Área | Resultado observado |
| --- | --- |
| Atajo | Pulsaciones sintetizadas en Hyprland real. Super+W abrió el gestor, Escape lo cerró y Super+Shift+W lo dejó cerrado. IPC confirmó cada transición. |
| Biblioteca | Búsqueda y selección con teclado y ratón en eDP-1. Se observó la portada del elemento y se comprobó que el fondo aplicado no cambió al seleccionarlo. |
| Catálogo | 13 ejecuciones nativas sobre 153 proyectos, 168 399 bytes, 0 errores. Mediana inicial 56,79 ms, rango 50,26–60,31 ms. La reapertura reutiliza el último catálogo de las mismas carpetas. |
| Apertura | Diez reaperturas por revisión. En la primera iteración, el tiempo desde entrada hasta estado abierto por IPC pasó de mediana 149,6 ms (133,1–285,4) a 243,5 ms (231,8–352,9). La consulta incluye entrega de entrada y sondeo. No mide la primera portada ni el primer clic aceptado. |
| Aplicación | Una reproducción del proyecto guardado en eDP-1 alcanzó activo con revelado a los 4,10 s observados por IPC. HDMI-A-1 seguía detenido. Se detuvo desde Ajustes y se comprobó el regreso al fondo estático y la igualdad de las preferencias de Orbital. |
| Reproducción | El proceso del motor usó 7,5 % de un núcleo y 242 780 KiB de RSS en una muestra de 4 s. La configuración era 144 FPS. La medición carece de línea base y no mide los FPS entregados. |
| Hub | Gestos de arrastre por los cuatro bordes y comprobación de persistencia/cancelación. La primera prueba lateral ocupaba casi todo el alto. El límite del carril de aplicaciones deja espacio de desplazamiento cuando el Hub se coloca libremente. |
| Ajustes | El escenario Wi-Fi pasó 74 comprobaciones aisladas. No se reprodujo localmente el límite de altura de CI. La suite completa local también recorrió el host bajo Weston. |
| Otras superficies | Las pruebas aisladas de Launcher, controles del Hub, centro rápido, historial, tarjetas de aviso y estados del bloqueo pasaron. La revisión visual y de interacción de todos los temas, tamaños y variantes sigue pendiente. |

Las mediciones y las capturas originales permanecen en el registro local de ejecución, bajo `~/.local/state/cortetsu/cierre-orbital-20261122/`. La comparación visual por varianza de píxeles quedó como dato exploratorio, porque el rediseño desplaza las celdas y el umbral también puede activarse con contenido ajeno a la portada. Faltan una medición comparable de primera apertura, límites de aplicación por tipo de proyecto y tiempos de fotograma. Usar las cifras de esta sesión como observaciones, no como certificación de fluidez.

## Continuación del 22 de noviembre de 2026

La medición con capturas de Wayland en una salida eDP-1 de 1920×1080 a 144 Hz y
escala 1, con corriente, separó la cabecera de la galería de una portada
conocida. Contra `b54d4807`, la mediana de la portada en reapertura bajó de
797,2 a 252,9 ms. La primera apertura quedó en 1260,5 y 1266,0 ms. El primer
muestreo de la portada tuvo nueve coincidencias en diez reaperturas frente a
diez en diez en la revisión con caché. La comparación usa el final del
intervalo de captura que contiene la coincidencia, con muestras y rangos en
el registro privado `continuacion/`.

El arranque del inspector animado se difiere hasta seleccionar el proyecto.
Escape cierra la biblioteca y se recupera el desplazamiento una vez calculada
la cuadrícula. La aplicación de la misma escena rondó 1,7 s en ambas
revisiones. El vídeo mostró más variación entre ejecuciones, mientras siguió
usando la misma política de decodificación. Las muestras de una franja del
escritorio y el estado del supervisor sirven para detectar cambios
presentados y delimitar la aplicación, con resolución insuficiente para
reconstruir los tiempos de fotograma del motor a 144 Hz.

En el Hub, la prueba de hover apunta al botón real de batería en cada
anclaje. Un porcentaje visible puede separar el botón de la campana. La
bandeja probó desaparición, reaparición, teclado y submenús en el compositor
anidado. Una notificación privada muestra un icono genérico y oculta
controles multimedia, progreso y acciones cuyo texto proviene del emisor.

El emisor de prueba del centro sustituyó una transferencia que seguía
mostrando el progreso inicial. La corrección sincroniza los campos que
cambian sin sustituir la tarjeta ni su ID en el historial. Un reemplazo
con el mismo plazo reinicia la expiración de un aviso visible que está
contando. La prueba usa la API D-Bus de notificaciones y el historial
nativo sobre un bus privado.

La búsqueda del centro filtra tanto las tarjetas de la sesión como las
guardadas, dentro de la pestaña elegida. El modo privado permite buscar por
emisor y excluye el contenido oculto de las coincidencias. El centro vacío
conserva su tamaño compacto.
