# Ajustes con la anatomía de Windows 11 Settings

Plan de diciembre de 2026. Cambia la forma de Ajustes; la paleta, los tokens de
`CortetsuDesign`, las preferencias, su persistencia y la búsqueda quedan igual.

## Qué fallaba

Visto en capturas del arnés a 880, 1280 y 1920 px:

- Dos columnas a partir de 1000 px: el orden de lectura salta de lado y una
  columna queda medio vacía (Sonido a 1920).
- Un panel por grupo con filas, sliders y filas de píldoras mezclados: no se
  distingue dónde acaba un ajuste y empieza el siguiente.
- Los valores excluyentes se muestran todos como píldoras (Resolución ocupa
  varias líneas) y el slider ocupa dos líneas completas.
- En la barra lateral, el borde de foco rodea la subpágina y tapa la barra de
  acento, y nada más distingue la categoría que la contiene.

## Referencia

- `SettingsCard` y `SettingsExpander` (WinUI Community Toolkit): una tarjeta por
  ajuste; icono, título y descripción a la izquierda; un control a la derecha;
  encabezado de sección como texto suelto; el desplegable de grupo es otra
  tarjeta con chevron.
- `NavigationView`: selección con fondo sutil y un indicador de 3 × 16 px en el
  borde izquierdo; los hijos van sangrados; un padre plegado con un hijo activo
  hereda el indicador.
- `ComboBox`: valor actual y chevron; flyout con la lista, navegable con flechas.

## Componentes compartidos que cambian

| Componente | Cambio |
|---|---|
| `controls/SettingsPage` | una columna de 960 px como máximo para todas las páginas |
| `controls/SettingsFlow`, `controls/SettingsColumns` | dejan de partir en dos columnas |
| `controls/SettingsCard` (nuevo) | el fondo de tarjeta: radio 6, relleno elevado, borde de 1 px |
| `controls/SettingsGroup` | sin panel; encabezado de texto; tarjetas separadas 4 px; da tarjeta a los hijos que no la traen |
| `controls/SettingRow` | la tarjeta de 64 px; icono de 16 px (el propio o el del grupo), título 14, descripción 12 |
| `controls/SettingSliderRow` | pasa a ser un `SettingRow` con slider compacto a la derecha |
| `controls/SettingSelect` (nuevo) | el único desplegable de Ajustes |
| `controls/SettingSelectRow` | sustituye a `SettingChoiceChips` y `ChoiceChip` |
| `Nexus`, `NexusRow` | indicador de selección, padre marcado, chevron y plegado animado |

Las galerías con vista previa (temas, variantes, iconos, fondos) no son grupos
de botones: conservan su rejilla dentro de la columna.
