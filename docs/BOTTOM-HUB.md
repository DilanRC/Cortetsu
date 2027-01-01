# Cortetsu Bottom Hub

## Estado canónico

El Bottom Hub es la barra inferior first-party de Cortetsu. Caelestia 2.4.0 sigue proporcionando temporalmente varios servicios de backend, pero ya no define la presentación del Hub.

La separación es deliberada:

- `BottomHub.qml` es el controlador/orquestador. Lee servicios, agrupa ventanas, ejecuta acciones de Hyprland y traduce estados de Caelestia a datos simples.
- `CortetsuBottomHubView.qml` es la raíz de presentación y no importa servicios de Caelestia/Hyprland.
- Los segmentos visuales reciben propiedades simples y emiten señales; nunca ejecutan acciones del compositor o de los servicios por su cuenta.
- `native-bottom-hub.py` fue retirado. El runtime copia directamente los módulos first-party versionados en el repositorio.

No existe un camino soportado que escriba directamente en `/etc/xdg/quickshell/caelestia`.

## Componentes first-party

- `BottomHub.qml`: controlador, ventana por monitor (máscara de entrada y zona reservada) y adapters de backend.
- `HubIpc.qml`: los destinos IPC `bottomHub` y `customDock`, sin estado propio.
- `HubToasts.qml`: los avisos breves de un monitor, en el lado interior de su Hub.
- `CortetsuBottomHubView.qml`: composición y geometría general.
- `CortetsuModeSegment.qml`: launcher, wallpaper, Clipboard y workspaces.
- `CortetsuWorkspaceDots.qml`: indicador/selector de workspaces.
- `CortetsuMediaSegment.qml`: lo que suena, junto a Núcleo.
- `CortetsuSpectrumView.qml`: el sonido dibujado, compartido con el fondo, el reproductor y los widgets.
- `CortetsuAppRail.qml`: favoritas y aplicaciones abiertas.
- `CortetsuMoreSegment.qml`: el botón «Más», cuando algo no cabe.
- `CortetsuTraySegment.qml`: bandeja SNI proyectada como datos simples.
- `CortetsuStatusSegment.qml`: volumen, red, Bluetooth, batería, notificaciones, reloj y sesión.
- `HubButton.qml`: botón visual Cortetsu reutilizable. `active` rellena el botón mientras su superficie está abierta; `indicator` marca un estado duradero (red o dispositivo conectado) con icono claro y una raya corta, sin relleno.
- `StatusPill.qml`: estados REC/DND/Awake.
- `CortetsuSurface.qml`: superficie visual base.
- `CortetsuIcon.qml`: iconografía first-party.
- `CortetsuText.qml`: texto first-party.
- `theme/CortetsuDesign.qml`: color, espaciado, radio y motion.
- `CortetsuTypography.js`: tipografía e icon font.

Las vistas no pueden depender de `Hypr`, `SystemTray`, `Audio`, `Nmcli`, `Bluetooth`, `UPower`, `Notifs`, `Recorder`, `DesktopEntries`, `GlobalConfig`, `Apps`, `Wallpapers`, `qs.services`, `Caelestia.Config`, `Colours`, `Tokens`, `StyledRect`, `StyledText`, `MaterialIcon` o `ColouredIcon`. El gate `scripts/features/test-native-bottom-hub.py` hace cumplir esta frontera.

## Isla de sonido

Aparece junto a Núcleo mientras algo suena y durante cinco minutos después de
pausarlo. Muestra carátula, título, artista y el sonido; sin nada que mostrar no
ocupa sitio ni lee el audio.

| Gesto | Resultado |
| --- | --- |
| Clic, `Intro` o `Espacio` | pausa o reproduce |
| Rueda | cambia de pista, una por gesto |
| Clic derecho, tecla Menú o dejar el puntero encima | abre el reproductor |

Al cambiar de pista se ensancha cuatro segundos con el título en color: ese es
el aviso. El reproductor (`qs ipc call bottomHub control media`) tiene la posición
de la pista, los controles, el verso que suena y los demás reproductores abiertos.
Manda el que suena; elegir otro a mano gana mientras siga abierto.

- Apagarla: Ajustes → Hub → Segmentos → Lo que suena
  (`bottomHub.segments.media`).
- El espectro usa `cava`, que solo corre mientras alguien lo muestra. Con el
  perfil de ahorro de energía o el Hub oculto, la isla lo suelta.
- La forma se elige en Ajustes → Visualizador de audio (`visualiserForm`):
  `bars`, `mirror`, `dots`, `wave`, `ring` u `horizon`. Vale para el fondo y el
  reproductor; donde un anillo no cabe se dibujan barras o espejo.
- El widget de escritorio «Anillo de sonido» pone la carátula dentro del anillo.

## «Más»: lo que no cabe

En una pantalla estrecha el Hub guarda detrás de un botón «Más» lo que no cabe, en
este orden: la música, la bandeja, las aplicaciones, los escritorios que no son el actual,
los cuatro controles del sistema (sonido, red, Bluetooth y batería) y el reloj. Se
quedan siempre el lanzador, el escritorio actual, la campana, los avisos de grabación y
micrófono, la sesión y «Más», que lleva a Ajustes en su cabecera. Las preferencias no
cambian: al haber sitio otra vez, todo vuelve.

- «Más» se abre con clic, `Intro` o dejando el puntero encima. Dentro, las flechas
  eligen, `Intro` hace lo mismo que haría el control en el Hub y `Escape` cierra. Si
  algo guardado de la bandeja pide atención o la batería está en las últimas, el botón
  lo marca. La fila elegida se conserva aunque la lista cambie.
- Si se pliega el control que tenía el teclado, el foco pasa a «Más»; si «Más»
  desaparece, al lanzador.
- La decisión es de `HubLayout.folded`: compara el sitio con lo que ocuparía cada
  parte, no con lo dibujado, para que un título corto no la haga ir y volver.
- Límite: lo que nunca se pliega ocupa unos 340 px. Por debajo se toca, y quedan el
  teclado (`SUPER`, `SUPER+I`) y la lista de «Más», que se desplaza.

Pruebas: `cortetsu/tests/test-hub-layout.node.js` (orden y píxel exacto),
`test-cortetsu-hub-islands-runtime.py` (de 1920 a 360 px, medidas calculadas contra las
dibujadas) y `test-hub-fold-nested.py` (540, 720 y 1080 px, abajo y de lado, con escalas
1, 1,25, 1,5 y 2, con ratón y teclado).

## Posición

Desde Cortetsu 3.0 la denominación visible es **Hub**. Los nombres internos
(`BottomHub.qml`, el destino IPC `bottomHub`, la clave `bottomHub` de las
preferencias y el namespace `cortetsu-bottom-hub`) se conservan.

El Hub se apoya en uno de ocho anclajes, el mismo para todas las pantallas o
uno propio por salida. `modules/HubAnchor.js` es el modelo: geometría pura,
sin compositor, probada en `tests/qml/bottomhub/tst_HubAnchor.qml`.

En el modo de edición, arrastra la silueta a cualquier punto de los cuatro
bordes y pulsa Enter para guardar por monitor. Las islas se agrupan en el
punto elegido. Escape cancela y Home recupera la posición inferior común.
Los ocho puntos siguen disponibles con clic o flechas.

| Anclaje | Borde | Islas |
| --- | --- | --- |
| `bottom-center` (por defecto), `top-center` | inferior, superior | repartidas: modo a un extremo, aplicaciones al centro, bandeja y estado al otro |
| `bottom-left`, `bottom-right`, `top-left`, `top-right` | inferior, superior | juntas en esa esquina |
| `middle-left`, `middle-right` | izquierdo, derecho | apiladas: las mismas islas en columna, sin rotar nada |

Reglas:

- Un valor desconocido se lee como `bottom-center`. Una preferencia dañada no
  puede dejar el Hub fuera de pantalla.
- La ventana reserva en su borde el grosor del Hub y nada más (`exclusiveZone`).
- La máscara de entrada es la unión de las islas, la franja de revelado y los
  toasts. El aire entre dos islas no captura el puntero.
- Los popouts llevan un alfiler (`CortetsuPinButton`). Anclado, el popout no se
  cierra al salir el puntero ni al abrir otro: el otro se muestra y al cerrarse
  vuelve el anclado. Hay uno por pantalla y dura hasta soltarlo, cerrar el
  shell, cambiar el Hub de borde o entrar en el modo edición. Con una ventana a
  pantalla completa o la barra lateral abierta se esconde y después vuelve.
- Un popout anclado se abre hacia el interior, centrado en el control que lo
  abrió y siempre dentro de la pantalla (`HubAnchor.popoutPosition`).
- OSD, avisos, sesión, panel lateral y Dashboard se apartan del borde que ocupa
  el Hub (`HubAnchor.reserved`, leído en `drawers/Panels.qml`).
- Los tooltips salen hacia el interior: debajo con el Hub arriba, al lado con
  el Hub lateral.
- En un Hub lateral el reloj muestra solo la hora y las píldoras REC/DND/Activo
  solo su icono; el tooltip sigue nombrándolas.

Cómo cambiarlo:

- Ajustes → Personalización → Hub → Posición: un selector con los ocho puntos,
  un solo paso de `Tab`, flechas para recorrerlos y `Enter` para elegir. Con
  más de una pantalla se elige a cuál aplica.
- IPC, que también sirve para recuperar un Hub mal colocado:

```sh
qs ipc call bottomHub -- anchor "" bottom-center      # todas las pantallas
qs ipc call bottomHub -- anchor HDMI-A-1 top-right    # solo esa salida
qs ipc call bottomHub clearAnchor HDMI-A-1            # vuelve a la común
qs ipc call bottomHub anchors                         # anclaje efectivo por salida
```

Preferencias (`~/.config/cortetsu/preferences.json`): `bottomHub.anchor`
(cadena común) y, por pantalla, las excepciones `bottomHub.anchor`,
`bottomHub.offset` y `bottomHub.position` de `screens`
([ADR-010](architecture/adr-010-per-screen-preferences.md)): siguen al monitor
aunque cambie de puerto. Los mapas por conector de 3.0
(`bottomHub.anchors/offsets/positions`) se adoptan al ver esa salida; los de
salidas no conectadas esperan en el mapa. Un archivo anterior a 3.0 no tiene
nada de esto y se comporta como `bottom-center`.

Prueba con compositor real: `scripts/integration/test-hub-anchors.py`, bajo
`ws2_run.py` (`--theme ID --shots DIR` guarda una captura por anclaje). Recorre los ocho anclajes en un Hyprland anidado y comprueba la
capa, la zona reservada, la posición del popout, el anclaje por monitor, el
rechazo de un valor desconocido y que el log de QML quede limpio.

Con «Ocultar automáticamente» (`bar.showOnHover`) el Hub vuelve desde el último
píxel de su borde. Su ventana queda dentro de las zonas exclusivas de las demás
superficies (el borde de pantalla reserva 1 px), así que `HubRevealEdges` pone en
el propio borde una tira de 3 px que ignora esas zonas; su hover cuenta como el
del Hub, también con el puntero quieto en el borde. Solo existe con el auto-hide
activo, porque cada ventana de capa cuesta un contexto GL. Un cambio de anclaje
con el auto-hide activo desmapea el Hub un ciclo: oculto no pinta, y sin eso el
compositor no recibía el borde nuevo. Prueba: `scripts/integration/test-hub-autohide-edge.py`.

Modo de edición (fase 4): «Mover» en Ajustes → Hub o `qs ipc call bottomHub editMode <salida>`;
se arrastra el Hub o se usan las flechas, Intro guarda, Escape cancela e Inicio vuelve a la
posición común. Prueba: `scripts/integration/test-hub-previews-edit.py`.

## Geometría

La ventana ocupa el largo útil de su borde menos 8 px por extremo.
`CortetsuBottomHubView` coloca cuatro islas a lo largo de él:

1. modo: lanzador y espacios de trabajo;
2. aplicaciones, centradas respecto al monitor cuando el Hub va repartido y
   limitadas por el espacio simétrico disponible;
3. bandeja adaptativa;
4. estado y sistema.

Las islas usan tamaño explícito derivado de su tamaño implícito; el riel de
aplicaciones usa `Flickable` únicamente cuando el contenido excede el espacio.

### Separación y orden (3.0)

Ajustes → Hub → «Disposición» (`bottomHub.spacing`, `bottomHub.order`):

- **Separación**: Compacta (8 px entre grupos, 3 entre bandeja y estado),
  Normal (12 / 4) o Amplia (20 / 6).
- **Orden**: cualquier permutación de Núcleo (modo), Aplicaciones y Sistema
  (bandeja + estado), desde el inicio del borde (izquierda o arriba).
  Repartido: el primer grupo empieza en el borde, el segundo se centra y el
  tercero termina en el borde opuesto; el central se acota entre sus
  vecinos para no solaparse con un grupo largo (Sistema en lateral). En una
  esquina, los grupos se encadenan desde ella.
- Todas las posiciones salen solo de longitudes de islas, nunca de la
  posición de otra isla: cambiar orden, anclaje o pack no forma bucles.
- `bottomHub.mirrored` (de una versión previa) se lee como Sistema · Apps ·
  Núcleo y se sigue escribiendo para versiones anteriores.
- **Densidad** (variante QML Next `bar`, Ajustes → Hub → Disposición →
  «Densidad del Hub», o `qs ipc call variants set bar compact`): Normal o
  Compacta. Las mismas islas en dos tamaños, leídos de `modules/HubMetrics.js`:
  Compacta toma 46 px del borde en lugar de 60, sus controles miden 36 px (el
  objetivo de clic mínimo) y el reloj queda en una línea, sin la fecha. Los
  paneles que se apartan del Hub se acercan lo mismo que adelgaza. Prueba:
  `scripts/features/test-cortetsu-bar-variants-runtime.py`.
- **Forma** (variante QML Next `hub`, Ajustes → Hub → Disposición →
  «Forma del Hub», o `qs ipc call variants set hub band`): Islas o Clásica.
  Clásica dibuja una banda continua del primer grupo al último (todo el borde
  si están repartidos), detrás de las
  islas; cada isla conserva sitio, tamaño y sus estados, pero deja de pintar
  su fondo. La banda sigue a las islas donde se dibujan, también mientras
  planean a su sitio nuevo, y recibe el puntero entre grupos. Prueba:
  `scripts/features/test-cortetsu-hub-shape-runtime.py`.
- **Densidad y forma por pantalla**: `hub.density` (`standard` | `compact`) y
  `hub.shape` (`islands` | `band`) son excepciones de pantalla
  (`ScreenPrefs.SCOPED`, reconocida por modelo y número de serie). Una pantalla
  sin excepción sigue la variante general. El Hub, sus popouts, los paneles y
  los widgets de escritorio leen la de su monitor con
  `CortetsuConfig.hubCompactOn(screen)` y `hubBandedOn(screen)`; no hay lectura
  global de ninguna de las dos. Todavía no tienen control en Ajustes (Settings
  Next). Pruebas: `test-cortetsu-bar-variants-runtime.py` en el gate y
  `scripts/integration/test-hub-per-screen.py` con dos salidas anidadas;
  `CORTETSU_TEST_HUB_MIXED=1` corre cualquier prueba anidada del Hub con dos
  densidades a la vez.
  Rollback: una generación anterior no conoce estas dos rutas. Las descarta al
  leer, su primer guardado las borra del disco, y su importador de perfiles
  visuales rechaza entero un perfil que las traiga.
- **Ritmo entre píldoras**: en modo y App Rail, `HubMetrics.pillGap` =
  `pillSpacing` + 2 × `pillInset` = 2 + 2 × 3 = 8 px. No son tokens de
  espaciado. Estado (7) y bandeja (6) tienen el suyo.
- Prueba: `scripts/features/test-cortetsu-hub-islands-runtime.py` recorre las
  6 órdenes en repartido, ambas esquinas y ambos laterales.

## Contrato de comportamiento

El controlador conserva las capacidades del Hub anterior:

- logo CachyOS → launcher;
- thumbnail → Wallpaper Manager;
- icono Clipboard → historial de portapapeles;
- click en workspace → cambio de workspace;
- app sin ventanas → lanzar;
- app abierta → enfocar; clicks sucesivos o rueda → recorrer ventanas;
- click central en app → cerrar ventana activa del grupo;
- click derecho → fijar/quitar de favoritas;
- tray → activación primaria/secundaria y menú nativo por hover;
- volumen → mute y rueda de nivel;
- red/Bluetooth → popout/centro correspondiente;
- batería → estado real y severidad crítica;
- notificaciones → centro inferior;
- `REC`, `DND`, `Awake` → acciones sobre los singletons reales;
- reloj → Calendar;
- power → Session;
- filtrado de ventanas por monitor.

`HubIpc.qml` sirve los IPC targets `bottomHub` y `customDock`. `customDock` es únicamente una compatibilidad de entrada para bindings existentes; no implica que exista un CustomDock visual.

## Tray

La vista consume el icono SNI resuelto por el controlador y lo muestra como `Image`. Ya no usa el `ColouredIcon` ni el recolor de Caelestia. Esto elimina una dependencia visual heredada, pero la legibilidad de iconos monocromos debe validarse en la sesión real; si algún icono necesita recolor, debe resolverse con una primitiva Cortetsu first-party y no reintroduciendo `Config.bar.tray.recolour`.

## Pomodoro

El Hub observa el evento canónico:

```text
$XDG_STATE_HOME/cortetsu/pomodoro-notification.json
```

No usa el namespace histórico `caelestia` para ese estado.

## Build e instalación

El camino soportado es siempre el runtime inmutable:

```bash
./scripts/cortetsu test
cortetsu install
cortetsu verify
cortetsu doctor
cortetsu status
```

`cortetsu/bin/build-runtime.sh` parte de la base exacta declarada en `compatibility.json`, aplica patches en staging, copia los módulos first-party y ejecuta las regresiones antes de promover una generación.

No usar `sudo install` sobre `/etc/xdg/quickshell/caelestia`, no reiniciar mediante `caelestia shell -d` y no editar el paquete del sistema.

## Validación automática

Los gates relevantes comprueban:

- frontera controller/view;
- ausencia de Material/Caelestia visual dentro de los componentes del Hub;
- comportamiento App Rail v3;
- arquitectura Bottom Hub v4;
- runtime generado idéntico al source first-party;
- base exacta de Caelestia 2.4.0;
- dos generaciones aisladas y rollback.

La CI no sustituye una instanciación real de QML en Hyprland. Después de fusionar un cambio del Hub debe validarse visualmente en la máquina.

## Validación real

Comprobar, como mínimo:

1. Hub visible y correctamente dimensionado en cada monitor.
2. launcher y Wallpaper Manager.
3. cambio de workspaces por click.
4. launch/focus/cycle/close/pin del App Rail.
5. tray: iconos legibles, activación, secundario y menús por hover.
6. volumen, red, Bluetooth y batería con sus popouts.
7. contador de notificaciones y centro inferior.
8. acciones REC/DND/Awake.
9. reloj → Calendar.
10. power → Session.
11. multimonitor y filtrado de ventanas.
12. un único proceso `qs` supervisado por `cortetsu-shell.service`.

## Rollback

El rollback soportado es el de generaciones Cortetsu:

```bash
cortetsu rollback
cortetsu verify
cortetsu shell reload
```

La recarga suave reutiliza el proceso y las ventanas de Quickshell. El reinicio
duro sólo es explícito y ahora es seguro para las aplicaciones persistentes de
Cortetsu: cada lanzamiento vive en un scope de usuario independiente y no
pertenece al cgroup del shell. ChatGPT Desktop puede permanecer abierto durante
esa operación.

Para diagnosticar una carga QML fallida:

```bash
journalctl --user -u cortetsu-shell.service -n 120 --no-pager
```

El rollback es coordinado con las generaciones de sistema; no se restaura el Hub copiando archivos manualmente desde `/etc`.
