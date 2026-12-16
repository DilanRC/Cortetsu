# Settings 2.0: matriz comparativa

Fecha: 3 de diciembre de 2026. Se leyó el código, no capturas ni documentación:

| Referente | Commit leído | Dónde vive su configuración |
| --- | --- | --- |
| end-4 (`dots-hyprland`) | `21733c3c` | `ii/modules/common/Config.qml` (un `JsonAdapter`), páginas en `ii/modules/settings/*.qml` (~143 controles) |
| Caelestia (`shell`) | `40bb89f2` | Plugin C++ `plugin/src/Caelestia/Config/*.hpp` (`CONFIG_PROPERTY`), capa por pantalla en `~/.config/caelestia/monitors/`, UI en `modules/nexus/` |
| Nebula | `9749c30` | `services/Settings.qml` (JSON), `services/HyprConfig.qml` aplica a Hyprland con `hl.config` |

La paridad control a control con end-4 sigue en
[`settings-end4-parity.json`](../../settings-end4-parity.json) (177 controles: 41
adaptados, 108 descartados con motivo, 28 en revisión). Esta matriz mira por
capacidad.

Estados: **Superado**, **Igualado**, **Parcial**, **Excluido**.
«—» significa que el referente no lo tiene en su código.

## Criterio

Una capacidad no se marca **Superado** por existir. Se valora en seis ejes:
profundidad (qué se puede cambiar), facilidad (cuántos pasos y si se entiende
sin leer código), integración (si el cambio llega a donde se ve), persistencia
(recarga, reinicio, rollback, perfiles), rendimiento (coste en reposo) y
calidad visual (ADR-008 en Ink, Washi y Kurogane). **Superado** exige estar al
nivel o por encima en todos y claramente por encima en al menos dos; si un eje
queda por debajo, la fila dice cuál.

## Matriz

| Capacidad | end-4 | Caelestia | Nebula | Cortetsu | Veredicto |
| --- | --- | --- | --- | --- | --- |
| Islas y barra (orden, segmentos, anclaje) | Barra: posición, utilidades, espacios | Barra: entradas, popouts, espacios | Presets por lado | 8 anclajes, orden e inversión, segmentos, clúster de estado, separación | Superado: más profundidad e integración; misma persistencia |
| Widgets de escritorio | Reloj, clima | — | Widgets con rejilla | 17 tipos, editor por monitor con ajuste a bordes y a rejilla, deshacer y rehacer, ocultar sin perder posición | Superado en profundidad |
| Configuración por monitor | Lista de pantallas de barra y avisos | `forScreen` sobre casi toda la config, sin UI, por nombre de conector | Disposición de monitores | **Nuevo**: capa con herencia y UI, clave por modelo y serie, desconectadas recordadas, en perfiles; 6 ajustes por pantalla más Hub, widgets y espacios | Parcial: mejor uso, persistencia y recuperación que Caelestia; menos alcance (6 rutas frente a casi todo) |
| Material del shell | Transparencia global | Escala de transparencia | Opacidad de barra | Por tema: opacidad, grano, contorno, radios, alturas | Superado |
| Ventanas de Hyprland | — | Borde y redondeo del shell, no de ventanas | `hl.config` en vivo, se pierde al recargar | Página Ventanas con límites compartidos JS/Lua, persistente en recargas y rollback (ADR-009) | Superado frente a Nebula en persistencia e integración; end-4 y Caelestia no lo tienen |
| Tipografías | Tres familias | Familia y escala por rol | — | Interfaz, títulos y kanji por tema | Igualado: Caelestia escala por rol, Cortetsu no |
| Tema de iconos | — | Familia de símbolos del shell | — | **Nuevo**: temas XDG con vista previa de 6 iconos propios, aplicados a GTK (GSettings) y Qt (qtengine), vuelta al sistema con respaldo, reaplicado al arrancar | Superado: ninguno elige el tema de iconos de las aplicaciones. Límite: Qt pide reabrir |
| Colores y esquemas | Material You, variantes, terminal | Esquemas y variantes | Matugen | Esquemas, variantes, origen, modo, proyección a Hyprland/Kitty/GTK/Qt con dueño | Superado en integración; profundidad similar a end-4 |
| Animaciones | Activar/desactivar | Escala de duración | Velocidad y reducir movimiento (shell) | Duración ×0,5–×2 en shell y Hyprland; reducir movimiento también en ventanas | Superado: un solo control gobierna shell y compositor |
| Overview | Filas, columnas, escala, activar | — | — | **Nuevo**: columnas, tamaño y separación de tarjetas, alcance (todas / pantalla / escritorio), orden (escritorio / reciente / título), vista previa (captura, en vivo, icono), realce; 4 de ellos por pantalla | Igualado o mejor en profundidad; end-4 tiene escala global y filas fijas que Cortetsu decide solo |
| Launcher, OSD, avisos, bandeja | Muchos interruptores | OSD, avisos, launcher | OSD por evento, bandeja | Launcher, avisos, OSD, bandeja, Hub | Igualado: end-4 tiene más interruptores sueltos |
| Fondo animado | Parallax | — | Transición, pausa | Orbital con pausa por contexto | Igualado |
| Perfiles de uso | — | — | — | Contextos con deshacer selectivo | Superado (sin equivalente) |
| Exportar, importar, recuperar | — | — | Presets de barra | Perfil visual con ventanas, animación, Overview, iconos y pantallas; deshacer la última importación; perfiles antiguos compatibles | Superado |
| Migración | — | Esquema en C++ | — | Ids antiguos, claves retiradas, saneado al cargar | Igualado |
| Búsqueda | En la ventana | — | Índice | Abre, desplaza y enfoca el control | Superado en facilidad |
| Vista previa | — | — | — | Tema y esquema sin confirmar; iconos con muestra real; Ventanas y Overview en vivo | Superado |
| Restablecimiento granular | — | — | Por sección | **Nuevo**: por ajuste, visible solo si difiere, desde el mismo predeterminado que usa la shell; más por sección y por pantalla (heredar) | Superado: Nebula llega a sección, ninguno a control |
| Diagnóstico | — | — | — | Página de servicios y dependencias | Superado |
| Teclado en Ajustes | Parcial | Parcial | Parcial | Navegación completa; los botones de reinicio son paradas de Tab | Superado |
| Umbrales de energía | Umbrales de batería | — | Batería baja | Fuera por decisión de Dilan | Excluido |

## Evidencia

- Código de referentes: commits de la tabla inicial; Caelestia `forScreen` en
  `plugin/src/Caelestia/Config/`, Overview de end-4 en
  `ii/modules/settings/` (opciones `overview.*`).
- Cortetsu: pruebas listadas en [SETTINGS.md](../../SETTINGS.md#entrega-final-de-settings-20)
  y ADR-009/ADR-010.
- Rendimiento y verificación física: CONTINUATION.md, sección «Entrega final».

## Lo que ninguno de los tres hace

- Una sola preferencia de animación gobierna shell y compositor.
- Ventanas de Hyprland desde Ajustes con límites comparados por prueba.
- Reinicio por control con el mismo predeterminado que usa la shell.
- Excepciones por pantalla que siguen al monitor, no al puerto.
- Tema de iconos de las aplicaciones con muestra real y vuelta al original.

## Pendiente real

1. Ampliar la capa por pantalla a más rutas (OSD, avisos, transparencia). Los
   mapas del Hub por conector ya migraron ([Hub 2.0](../hub-2.0/ESPECIFICACION.md)).
2. Escala tipográfica por rol (Caelestia).
3. Umbrales de energía: excluidos por decisión de Dilan.
