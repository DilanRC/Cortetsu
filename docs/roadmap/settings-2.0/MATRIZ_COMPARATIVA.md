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

Leyenda de Cortetsu: **Superado**, **Igualado**, **Parcial**, **Pendiente**.
«—» significa que el referente no lo tiene en su código.

## Matriz

| Capacidad | end-4 | Caelestia | Nebula | Cortetsu | Estado frente a end-4 |
| --- | --- | --- | --- | --- | --- |
| Islas y barra por separado (orden, segmentos, anclaje) | Barra: posición, utilidades, espacios | Barra: entradas, popouts, espacios | Barra: presets por lado | Hub: 8 anclajes, orden e inversión de islas, segmentos, clúster de estado, separación | Superado |
| Widgets de escritorio | Reloj (cookie/digital), clima | — | Widgets con ajuste a rejilla | Reloj, calendario, clima, sistema, notas; editor por monitor; ocultar sin perder posición | Superado |
| Configuración por monitor | Lista de pantallas de la barra, monitor de avisos | Capa completa por pantalla (`forScreen`) sin UI | Disposición de monitores | Hub por monitor, widgets por monitor, espacios por monitor, disposición y presets de pantalla | Parcial: no hay capa general por monitor como Caelestia |
| Material del shell (transparencia, grano, contorno) | Transparencia global | Escala de transparencia | Opacidad de barra | Por tema: opacidad, grano, contorno, radios, alturas; tres materiales distintos | Superado |
| Ventanas de Hyprland: separación, borde, esquinas, opacidad, desenfoque, sombra | — | Grosor/redondeo del borde del shell | `hl.config` en vivo, sin límites compartidos | **Nuevo**: página «Ventanas», persistido en `preferences.json`, leído por `hyprland.lua` con los mismos límites; reinicio con confirmación | Superado (end-4 no lo ofrece) |
| Tipografías | Familias principal, título, monoespaciada | Familia y escala por rol | — | Fuente de interfaz, títulos y kanji por tema | Igualado |
| Tema de iconos | — | Familia de símbolos | Logo del sistema | — | Pendiente (ninguno elige tema GTK de iconos) |
| Colores y esquemas dinámicos | Material You desde el fondo, variantes, terminal | Esquemas y variantes | Matugen | Esquemas, variantes, origen fondo/manual, modo claro/oscuro, proyección a Hyprland, Kitty, GTK y Qt con dueño explícito | Superado |
| Animaciones | Activar/desactivar | Escala de duración | Velocidad y reducir movimiento (solo shell) | **Nuevo**: duración ×0,5–×2 sobre todos los tokens y sobre las curvas de Hyprland; «Reducir movimiento» también apaga las de ventanas | Superado |
| Hub/barra, Launcher, Overview, OSD, avisos, bandeja | Muchos interruptores | OSD, avisos, launcher | OSD por evento, bandeja | Launcher, avisos, OSD, bandeja, Hub; Overview sin página propia | Igualado; Overview pendiente |
| Fondo animado (Orbital) | Parallax | — | Transición, pausa en batería/pantalla completa | Página Fondo, Orbital con pausa por contexto | Igualado |
| Perfiles de uso | — | — | — | Contextos: Universidad, Desarrollo, Gaming, Batería y propios, con deshacer selectivo | Superado |
| Exportar, importar, recuperar | — | — | Presets de barra | Perfil visual (ahora con ventanas y animación), contextos; **nuevo** «Deshacer la última importación» con respaldo automático | Superado |
| Migración | — | Migración de esquema en C++ | — | Ids antiguos como enlaces, claves retiradas ignoradas, `preferences.json` saneado al cargar | Igualado |
| Búsqueda de ajustes | Búsqueda en la ventana | — | Índice de ajustes | Búsqueda en barra lateral que abre, desplaza y enfoca el control | Superado |
| Vista previa | — | — | — | Vista previa de tema y esquema sin confirmar; Ventanas se aplica en vivo | Superado |
| Restablecimiento granular | — | — | Por sección | Tema (colores, material, geometría), Ventanas, contextos | Igualado; sin reinicio por control |
| Diagnóstico | — | — | — | Página Diagnóstico de servicios y dependencias | Superado |
| Teclado completo en Ajustes | Parcial | Parcial | Parcial | Navegación entera, Tab, flechas, Ctrl+F, Alt+Izquierda | Superado |
| Política de energía de emergencia | Umbrales de batería | — | Batería baja | Fuera por decisión (ver parity JSON, `review-required`) | Pendiente por decisión |

## Lo que ninguno de los tres hace

- Una sola preferencia de animación gobierna la shell y el compositor.
- Las ventanas de Hyprland se configuran desde Ajustes con límites que una
  prueba compara entre la UI (`WindowStyle.js`) y el lector Lua.
- Deshacer una importación conserva lo que el usuario cambió después fuera de
  los ajustes visuales.
- Contextos con autoridad única: si la automatización tiene un dominio, el
  contexto no lo toca y lo dice.

## Pendiente real

1. Capa general por monitor (como la de Caelestia), más allá de Hub, widgets y espacios.
2. Página de Overview.
3. Selector de tema de iconos GTK.
4. Reinicio por control.
5. Umbrales de energía, excluidos por decisión de Dilan.
