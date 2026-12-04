# Hub 2.0: especificación y estado (4 de diciembre de 2026)

Estado global: **PARTIAL**. La prioridad arquitectónica (preferencias de
posición por pantalla, ADR-010) está hecha y verificada en Hyprland anidado.
El rediseño visual y la profundización de popouts no empezaron: no hay
cambios visuales en esta entrega. Arquitectura vigente: [BOTTOM-HUB.md](../../BOTTOM-HUB.md).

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
| 5 | Islas Premium Sobria | Radios, contornos, transparencia del tema y estados hover/pressed/focus/disabled/loading diferenciados en Ink, Washi y Kurogane; capturas por anclaje y tema | Pendiente |
| 6 | Popouts | Audio con selección de dispositivo y readback; red y Bluetooth con acciones existentes y errores reales; un popout por monitor; foco y Escape | Pendiente de auditoría |
| 7 | Bandeja | Iconos SNI legibles en los tres temas, menús y submenús con teclado | Pendiente (QA en sesión real) |
| 8 | Rendimiento | Línea base y final de RSS/CPU de `qs`, apertura de popouts, sin superficies ni contextos GL nuevos | Sin cambios de superficies en esta entrega; medición pendiente con el rediseño |

## Rollback

La migración reescribe `preferences.json`: las entradas por conector de las
pantallas conectadas pasan a `screens`. Una generación anterior a este cambio
no conoce esas rutas y las descarta al guardar; ese Hub vuelve al anclaje común
(nunca fuera de pantalla) y se recoloca con
`qs ipc call bottomHub -- anchor <salida> <anclaje>`. Antes de instalar,
`cp ~/.config/cortetsu/preferences.json ~/.config/cortetsu/preferences.json.pre-hub20`
permite volver al archivo exacto.
