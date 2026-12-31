---
name: Cortetsu
description: Shell personal forjado en sumi, tetsu y washi para Hyprland
colors:
  sumi: "#0B0D10"
  tetsu: "#171B21"
  surface-high: "#222831"
  surface-glass: "#1B2028"
  surface-glass-strong: "#202731"
  washi: "#E7E0D5"
  on-surface-muted: "#AAB1BA"
  muted: "#99A0AA"
  outline-variant: "#505862"
  indigo: "#334E68"
  indicator: "#5F7FA0"
  primary-container: "#263E53"
  secondary: "#526D82"
  secondary-container: "#293B4A"
  vermillion: "#D64B32"
  success: "#7A9B83"
  warning: "#C49A62"
typography:
  body:
    fontFamily: "Rubik, sans-serif"
    fontSize: "13px"
    fontWeight: 400
  body-large:
    fontFamily: "Rubik, sans-serif"
    fontSize: "14px"
  label:
    fontFamily: "Rubik, sans-serif"
    fontSize: "12px"
    fontWeight: 500
  label-small:
    fontFamily: "Rubik, sans-serif"
    fontSize: "11px"
rounded:
  small: "8px"
  medium: "12px"
  large: "20px"
  surface: "28px"
  pill: "999px"
spacing:
  unit: "4px"
  compact: "8px"
  standard: "12px"
  comfortable: "16px"
  spacious: "24px"
  section: "32px"
components:
  button-primary:
    backgroundColor: "{colors.indigo}"
    textColor: "{colors.washi}"
    rounded: "{rounded.medium}"
    height: "40px"
  button:
    backgroundColor: "{colors.surface-glass-strong}"
    textColor: "{colors.washi}"
    rounded: "{rounded.medium}"
    height: "36px"
  list-row:
    textColor: "{colors.washi}"
    rounded: "{rounded.medium}"
    height: "52px"
  surface:
    backgroundColor: "{colors.surface-glass}"
    rounded: "{rounded.surface}"
  danger:
    backgroundColor: "{colors.vermillion}"
    textColor: "{colors.washi}"
---

# Design System: Cortetsu

**Única fuente de diseño.** Los valores salen de
`dotfiles/home/.config/cortetsu/ui.toml`, compilado a
`cortetsu/theme/CortetsuDesign.qml`; si discrepan, gana `ui.toml`. La marca está
en `docs/IDENTITY.md` y el motor de temas en `docs/THEMING.md`. Los documentos de
diseño anteriores son historia (`docs/history/design/`). El porqué de cada regla
nueva, con su evidencia, está en `docs/design/AUDITORIA-2026-12-24.md`.
La verificación estática es
`scripts/verification/qml-design-lint.py`. Un hallazgo intencionado lleva
`// design-lint: allow <regla>: <motivo>` en su línea o en la anterior; sin
motivo no cuenta. Cada superficie rediseñada queda a cero en `--strict` dentro
de `scripts/verification/build-regressions.sh`.

## Overview

**Creative North Star: "Transformación bajo presión"** (el `identity.concept` de
`ui.toml`).

Acero ennegrecido sobre tinta: superficies oscuras con tinte frío, texto en papel
cálido, un índigo nocturno para lo que se toca y un bermellón que solo aparece
cuando algo pide atención. La estética samurái es de oficio, no de disfraz: corte
preciso, *ma* deliberado, nada decorativo que no cargue información.

Dilan prefiere expresividad (PRODUCT.md): las superficies tienen presencia por
material, profundidad y transiciones con intención. Lo que se usa decenas de veces
al día abre al instante; la expresividad se concentra en superficies ocasionales.

**Key Characteristics:**
- Neutrales siempre teñidos (sumi/tetsu fríos, washi cálido); nunca negro o gris puro.
- Un acento de interacción (índigo) y uno de peligro (bermellón).
- Densidad de herramienta: filas de 52 px, controles de 36 px, rejilla de 4 px.
- Movimiento corto, sin rebote, interrumpible.

## Recorrido

Lo primero es cómo se llega y a dónde se sigue; la apariencia viene después.

- **La regla de la salida.** Ninguna pantalla termina en un callejón. Un estado
  vacío o de error dice qué pasó y ofrece el siguiente paso con un botón
  (`CortetsuStateMessage.actionLabel`). Si de verdad no hay ninguno, el código
  lleva escrito el motivo. Lo comprueba el linter (`state-dead-end`).
- **Volver no pierde nada.** Sección, filtros, elemento elegido y posición se
  conservan al ir a un elemento relacionado y regresar.
- **Toda acción responde donde se pulsó:** en curso, hecho o fallido con su
  motivo. Lo reversible ofrece «Deshacer»; lo que escribe fuera del equipo enseña
  antes qué hará.
- **Solo conexiones con datos.** Dos cosas se enlazan si comparten una clave real
  (un sha, un identificador, una fecha), nunca por parecido.
- **El color no va solo.** Un estado se lee también por icono o texto.

## Colors

Paleta de tinta y acero con papel cálido; el color es escaso y siempre significa algo.

### Primary
- **Índigo nocturno** (#334E68): selección y acción primaria como relleno, con
  texto washi. Sobre tetsu no llega a 3:1, así que no se usa como indicador.
- **Índigo indicador** (#5F7FA0, `colorIndicator`): pistas, rellenos de control y
  contornos activos. Con un esquema dinámico, su primario se aclara hasta 3:1.

### Secondary
- **Acero azulado** (#526D82) y su contenedor (#293B4A): estados secundarios y chips.

### Tertiary
- **Bermellón** (#D64B32): peligro, error, grabación, atención.

### Neutral
- **Sumi** (#0B0D10): el vacío del escritorio y la base del scrim.
- **Tetsu** (#171B21): superficie base.
- **Tetsu alto** (#222831), **vidrio** (#1B2028), **vidrio fuerte** (#202731):
  capas de profundidad tonal.
- **Washi** (#E7E0D5): texto principal.
- **Washi apagado** (#AAB1BA) y **gris acero** (#99A0AA): texto secundario y contornos.

### Named Rules
**La regla de las dos voces.** Índigo para interacción, bermellón para peligro.
Ningún otro color de marca compite con ellos.

**La regla del contraste calculado.** Todo texto llega a 4.5:1 sobre su superficie
y todo indicador a 3:1. El par de tokens del texto secundario se exige a 5.5:1,
porque el grano y el vidrio le quitan hasta un punto: así la captura da 4.5.
El texto no se atenúa con transparencia (`color-faded-text`): se usa su rol.
En captura se mide con `scripts/verification/measure-composited-contrast.py --words`. `CortetsuDesign.readable()` corrige los roles de texto de
esquemas dinámicos; el linter comprueba los pares de tokens.

## Typography

**Body Font:** Rubik (con la sans-serif configurada como respaldo)
**Icon Font:** Material Symbols Rounded, o Sharp u Outlined si el tema lo pide (obligatoria;
otra familia convierte iconos en palabras).
En Arch es `ttf-material-symbols-variable`, no `ttf-material-icons`. Se comprueba con
`fc-match --format='%{family[0]}' 'Material Symbols Rounded'`.

**Character:** Rubik es redondeada y legible a 11–14 px; la jerarquía sale del
peso y del espacio, no de tamaños grandes.

### Hierarchy
- **Body** (400, 13 px): texto de filas y contenido.
- **Body Large** (14 px): títulos de fila y valores.
- **Label** (500, 12 px): etiquetas y botones.
- **Label Small** (11 px): metadatos.
- Los tamaños `display*` de `modules/CortetsuTypography.js` cubren lecturas
  destacadas de Dashboard y Focus.

## Layout

Rejilla de 4 px. Espaciados 8/12/16/24/32. Filas de 52 px, controles de 36 px
(40 px primarios), pestañas y filas de navegación de 40 px (`tabHeight`) y
filas de dos líneas de 56 px (`twoLineRowHeight`). Las dos últimas miden siempre
4 px más que el control y la fila de su tema: kurogane, control 30, fila 44,
pestaña 34 y dos líneas 48; washi, 38, 58, 42 y 62. Objetivo de clic mínimo 36 px. El BottomHub reserva 66 px
inferiores para que las tarjetas transitorias no lo tapen. Cada superficie se
prueba a escala 1.0, 1.5 y 2.0 y en dos monitores.

## Elevation & Depth

Profundidad tonal: sumi → tetsu → vidrio → vidrio fuerte. Las superficies
flotantes usan `overlayOpacity` 0.94 y el scrim no pasa de `scrimOpacity` 0.22
salvo en modales. Las sombras son semitransparentes y ambientales, nunca un borde
sólido como sustituto de elevación.

### Named Rules
**La regla de una sola superficie.** No se anida `CortetsuSurface` dentro de otra:
dentro de una superficie se separa con espacio, divisores finos o vidrio fuerte.

## Materiales

El material distingue un tema de otro tanto como el color: tinta, papel, acero,
laca, tela y cerámica (`CortetsuInkPanel`, [docs/THEMING.md](docs/THEMING.md#materiales)).
Los valores de esta página son los de Ink; los otros quince temas cambian letra,
geometría, iconos y color con los mismos tokens. Una superficie nunca pregunta en
qué tema está: usa el token y, si dibuja algo propio, mira el material.

## Iconos

`CortetsuIcon` es el único que dibuja un icono y aplica los ejes de la fuente:

- **Relleno (`fill`)**: elegido o encendido, y nada más. Un icono en reposo va
  siempre en contorno.
- **Peso**: el del tema (`iconWeight`), entre 300 y 500.
- **Tamaño óptico**: 20, 24 o 40 según el tamaño, para que uno grande no salga
  grueso. Son tres valores y no uno por tamaño porque cada uno abre otra fuente.

## Shapes

Radios 8 / 12 / 20 / 28 y píldora. Controles en 12, tarjetas en 20 y superficies
grandes en 28. Geometría firme; divisores de 1 px como cortes.

## Components

Primitivos en `cortetsu/components/`: `CortetsuButton`, `CortetsuToggle`,
`CortetsuSlider`, `CortetsuListRow`, `CortetsuChoiceCard`, `CortetsuActionTile`,
`CortetsuActionRow`, `CortetsuTab`, `CortetsuSectionHeader`, `CortetsuTooltip` y
`CortetsuPopupHost`. Todos tienen estados deshabilitado, hover, pulsado, foco
visible y seleccionado cuando aplica; se activan con Enter, Return o Space.
La pulsación escala solo el contenido pintado a `pressScale` en 120 ms, para que
el área de clic no cambie. El foco es un anillo washi de 2 px; el contorno en
reposo es una línea translúcida, el activo es índigo y solo el peligro es bermellón.
`CortetsuPopupHost` es el único dueño de Escape, clic fuera y foco.

### Elegido, activo y foco

Tres papeles y una forma para cada uno:

| Papel | Qué significa | Forma |
| --- | --- | --- |
| Sección actual | Dónde estoy (pestaña, menú) | Relleno `colorPrimaryContainer` con texto `colorOnPrimaryContainer` |
| Elemento elegido | Sobre qué actúan los botones | El mismo relleno, en la fila o la tarjeta |
| Foco | Qué recibe la siguiente tecla | Anillo washi de 2 px, además de lo anterior |

El Dashboard marca su zona con un trazo de pincel bajo la palabra: es su firma
y no se usa en otra superficie.

Orbital es la excepción: imita Wallpaper Engine por decisión de Dilan
(2026-12-18) y usa los tokens de `modules/wallpaper/WeTheme.js`.

### Nombre accesible

Todo control con `MouseArea` o `TapHandler` declara `Accessible.role` y
`Accessible.name`, o usa un primitivo que ya lo hace (`a11y-unnamed-control`).
Una acción por arrastre tiene siempre otra por botón o teclado.

## Motion

Tokens de `ui.toml [motion]`, leídos siempre desde `CortetsuDesign`:

| Elemento | Token | Duración |
|---|---|---|
| Pulsación (escala `pressScale` 0.97) | `motionFastMs` | 120 ms |
| Tooltip (entrada; retardo `tooltipDelayMs` 240 solo para el primero) | `motionTooltipMs` | 150 ms |
| Popover y menú, entrada / salida | `motionPopoverMs` / `motionPopoverExitMs` | 200 / 150 ms |
| Launcher (opacidad y escala 0.95 → 1 desde el centro); cierra sin animación | `motionInstantMs` | 80 ms |
| Overview (solo opacidad) y selector Alt+Tab; se abren con una tecla | `motionSummonMs` / `motionSummonExitMs` | 140 / 100 ms |
| Panel, entrada / salida | `motionPanelMs` / `motionPanelExitMs` | 320 / 240 ms |
| Drawer y BottomHub | `motionDrawerMs` | 400 ms |
| Cambios de contenido | `motionInstantMs` / `motionStandardMs` / `motionDeliberateMs` | 80 / 180 / 240 ms |

Curvas (`Easing.BezierSpline` + `easing.bezierCurve`):

- `easeOut` (0.23, 1, 0.32, 1): entradas y popovers. Es la curva por defecto de
  `Anim`, `CAnim` y `CortetsuAnim`.
- `easeInOut` (0.77, 0, 0.175, 1): la interfaz moviéndose en pantalla (tipos `Emphasized*`).
- `easeDrawer` (0.32, 0.72, 0, 1): drawers y BottomHub.

**Reducir movimiento** (Ajustes → Apariencia → Superficies) pone cada `motion*Ms`
a 0 y detiene los bucles decorativos; las opacidades y posiciones siguen
cambiando, solo que al instante. El retardo de los tooltips no es movimiento y se
mantiene. Las barras de carga infinitas no dependen de esos tokens.

Reglas que verifica el linter:

- sin rebote, elástico ni sobreimpulso;
- ease-in solo en salidas;
- la escala nunca parte de menos de 0.95 (también en un `NumberAnimation` sobre `scale` con `from:`);
- nada pasa de 300 ms salvo drawers (500 ms);
- se animan opacidad, escala y x/y; no `width`/`height`.

Reglas manuales (no decidibles estáticamente): una acción iniciada por teclado no
anima; las salidas son más rápidas que las entradas.

## Do's and Don'ts

- **Do** leer cada color, radio y duración de `CortetsuDesign`.
- **Do** dar a cada superficie estados de carga, error y vacío.
- **Do** probar con nombres largos, listas vacías y cifras enormes.
- **Don't** usar negro o gris puro, ni texto gris sobre fondo de color.
- **Don't** añadir un segundo acento de marca.
- **Don't** implementar Escape o foco fuera de `CortetsuPopupHost`.
- **Don't** editar `CortetsuDesign.qml` o `CortetsuDesignDefaults.js` a mano.
