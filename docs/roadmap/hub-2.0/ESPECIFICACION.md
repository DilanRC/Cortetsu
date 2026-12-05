# Hub 2.0: especificación y estado (4 de diciembre de 2026)

Estado global: **DONE**. Posición por pantalla (ADR-010) con
migración e indicadores de estado sin ruido: hechos, probados, instalados y
adoptados en la sesión real; la reconexión de HDMI-A-1 conserva el anclaje
(2026-12-04). El cambio de puerto de un monitor físico está en el
[seguimiento](../../CONTINUATION.md#seguimiento). Arquitectura vigente: [BOTTOM-HUB.md](../../BOTTOM-HUB.md).

## Principios

- Un solo Hub. Se conservan `BottomHub.qml` (controlador, IPC), la vista
  `CortetsuBottomHubView.qml`, los segmentos de propiedades y señales,
  `HubAnchor.js` y los servicios existentes como autoridad del estado.
- Nada de servicios residentes nuevos ni QML paralelos: cada criterio se
  cumple sobre el componente que ya lo posee.
- Un control sin backend no se muestra como si funcionara.

## Inventario de partida

| Área | Ya existía (3.0 / Settings 2.0) | Defecto demostrable |
| --- | --- | --- |
| Ocho anclajes, máscara por islas, `exclusiveZone`, popouts hacia dentro | Sí, `test-hub-anchors.py` | — |
| Modo de edición (ratón, flechas, Intro, Escape, Inicio) | Sí, `test-hub-previews-edit.py` | — |
| Auto-hide y revelado desde el borde | Sí, `test-hub-autohide-edge.py` | — |
| Orden (6 permutaciones) y separación por pantalla | Sí, `test-cortetsu-hub-islands-runtime.py` | — |
| Posición por monitor | Por nombre de conector (`bottomHub.anchors/offsets/positions`) | Al cambiar de puerto el monitor perdía su sitio; ADR-010 lo dejaba como deuda |
| Popouts first-party (audio, red, Bluetooth, batería, bandeja, ventana) | Sí, `bar/popouts/` | Sin auditar en esta entrega |
| Bandeja sin recolor de Caelestia | Sí | Legibilidad de iconos monocromos sin validar en sesión real |

## Criterios de aceptación

| # | Característica | Criterio verificable | Estado |
| --- | --- | --- | --- |
| 1 | Posición por pantalla (ADR-010) | Anclaje, distancia a la esquina y punto libre se guardan en `screens[clave].overrides` (`bottomHub.anchor`, `bottomHub.offset`, `bottomHub.position`); la misma pantalla en otro puerto los recupera | **Hecho**: `test-cortetsu-screen-prefs.py`, `test-hub-anchors.py` |
| 2 | Migración compatible | Un `preferences.json` de 3.0 con mapas por conector se adopta al ver esa salida; la entrada de una salida no conectada se conserva hasta que aparezca; una excepción existente gana | **Hecho**: ambas pruebas, incluido un reinicio del shell anidado con un archivo 3.0 |
| 3 | IPC y Settings sin cambios de contrato | `anchor`, `clearAnchor`, `anchors`, `editMode` aceptan el conector como antes; «Usar la posición común» borra anchor, punto y distancia | **Hecho**: `test-hub-anchors.py`, `test-hub-previews-edit.py` |
| 4 | Herencia y restauración | Sin excepción la pantalla sigue `bottomHub.anchor`; `forScreen` y `globalValue` conocen las tres rutas; la página Ajustes por pantalla puede olvidar la pantalla | **Hecho** (código y prueba unitaria); la lista de Ajustes por pantalla no se comprobó visualmente |
| 5 | Islas Premium Sobria | Estados diferenciados en Ink, Washi y Kurogane; capturas por anclaje y tema | **Hecho**. La auditoría (24 capturas: 8 anclajes × 3 temas, `test-hub-anchors.py --theme --shots`) confirmó islas, radios, material del tema y popouts hacia el interior. Defecto corregido: red y Bluetooth conectados mostraban relleno, contorno, raya y desplazamiento a la vez, como un panel abierto permanente; ahora `HubButton.indicator` (icono claro y raya) y `active` (relleno) son estados distintos. Regresión: `test-hub-button-focus-runtime.py` (18 comprobaciones) |
| 6 | Popouts | Dentro de pantalla y hacia el interior en los 8 anclajes; audio con estado vacío real; batería por hover que se mantiene; un popout que se cierra al mover el Hub | **Hecho** en anidado (`test-hub-anchors.py`, tres temas). Red y Bluetooth: backend y foco cubiertos por `test-cortetsu-hub-controls-runtime.py`; sin pulsarlos a mano en la sesión real |
| 7 | Bandeja | Iconos SNI con sus colores, sin recolor | **Hecho** en la sesión real (captura del Hub en eDP-1, tema activo): legibles. Ink, Washi y Kurogane en anidado sin iconos SNI reales |
| 8 | Rendimiento | Reposo de `qs` antes y después, sin superficies nuevas | **Hecho**: 30 s en reposo, antes 0,10 % CPU, 360 MiB RSS, 63 hilos, 102 fds; después 0,13 %, 342 MiB, 63, 102; un solo `qs`; mismas capas (una por pantalla). Sin superficies, temporizadores ni contextos GL nuevos |

## Rollback

La migración reescribe `preferences.json`: las entradas por conector de las
pantallas conectadas pasan a `screens`. Una generación anterior a este cambio
no conoce esas rutas y las descarta al guardar; ese Hub vuelve al anclaje común
(nunca fuera de pantalla) y se recoloca con
`qs ipc call bottomHub -- anchor <salida> <anclaje>`. Antes de instalar,
`cp ~/.config/cortetsu/preferences.json ~/.config/cortetsu/preferences.json.pre-hub20`
permite volver al archivo exacto.

## Segunda ronda (QA física del 4 de diciembre)

Pedida por Dilan tras usar el Hub instalado:

| Hallazgo | Causa | Arreglo y prueba |
| --- | --- | --- |
| La batería no mostraba su estado real: al 100 % en AC salía el rayo de carga | `CortetsuPower.charging` contaba `FullyCharged` y `PendingCharge` como carga | `CortetsuPower.batteryState` (`charging`, `plugged`, `discharging`, `none`); el Hub dibuja un medidor con el nivel real, rayo solo cargando, enchufe en AC sin cargar, rojo en crítico; el popout dice «Cargando» solo cargando. `test-cortetsu-hub-controls-runtime.py` |
| Icono Wi-Fi poco claro | cuña de Material con relleno parcial | arcos (`wifi_1_bar`, `wifi_2_bar`, `wifi`) sobre una pista atenuada (`HubButton.iconTrack`) |
| Iconos demasiado pequeños | estado a 22 px; iconos de app en espacios a 14 px sobre una barra de 6 px | estado a 26 px; app a 20 px sin barra, el espacio activo sobre un chip de acento. `tst_HubControls.qml` |
| Texto de ventanas detrás se leía a través de los popouts | el popout usaba la opacidad de las islas (0,82) | suelo de 0,94 solo en popouts (`CortetsuPopupSurface`), sin blur ni coste de GPU. `test-cortetsu-hub-controls-runtime.py` falla sin él (0,817) |

QA física con puntero real (`vinput`, protocolo Wayland de puntero virtual;
`ydotoold` no arranca: `/dev/uinput` responde «No such device»), sin teclas, en
eDP-1: el barrido por hover abre audio, red, Bluetooth y batería; clic real en
cada uno abre su popout hacia dentro; el popout sigue abierto con el puntero
dentro y se cierra al salir; la campana abre el centro de avisos. 18/18.

Memoria (Hyprland anidado, una salida, 25 s tras arrancar): `a94b7b96`
354 MiB RSS, Hub 2.0 317 MiB. En la sesión real, tras un reinicio limpio con
dos monitores: 605 MiB RSS, 0,10 % CPU en reposo, 65 hilos, un solo `qs`. La
cifra de 342–360 MiB anterior era del proceso de 9 h ya recargado, no
comparable con un arranque en frío.
