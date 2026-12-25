# Temas 2.0: doce materiales nuevos e iconos con voz

Misión abierta el 2026-12-25. Dilan pidió «más temas para el sistema, mínimo 10, y
pulir diseño e iconos», y que el encargo detallado lo escribiera el agente. Es este.

## De dónde sale

Visto o medido el 2026-12-25 sobre `d8e7b35c`:

| Hallazgo | Evidencia |
| --- | --- |
| Hay tres temas y unas ochenta paletas: otra paleta no sería un tema | `cortetsu/data/schemes/`, `theme-profiles.json` |
| La lista «ink, washi, kurogane» está escrita a mano en Rust, QML, JS y Bash | `git grep kurogane` |
| `CortetsuIcon` declara `fill` y `grade` y no los usa: quien pide un icono relleno lo recibe vacío | `CortetsuIcon.qml`, `HealthBanner.qml`, `FileChooserRow.qml` |
| Los iconos de 28 a 44 px usan el trazo dibujado para 24 y salen gruesos | Captura con y sin el eje `opsz` |
| En Washi, el verde y el amarillo de la terminal se leen a 2,0:1 y 1,9:1 sobre el papel | `ThemePalettes.json` |
| En Ink, el azul y el magenta de la terminal se leen a 2,3:1 y 2,8:1 | `ThemePalettes.json` |
| La galería pone dos botones por tema: con quince temas serían treinta | `ThemeGallery.qml` |

## Qué es un tema

Un tema cambia cinco cosas a la vez, y dos temas no comparten la misma combinación:

1. **Material**: cómo se dibuja un panel, no solo de qué color es.
2. **Letra**: familia de títulos y de interfaz, entre las que instala Cortetsu.
3. **Geometría**: radios, alto de fila y de control, y aire entre secciones.
4. **Iconos**: familia (redonda, recta o de contorno) y peso del trazo.
5. **Color**: fondo, texto, un solo acento y los doce tonos de la terminal.

El bermellón sigue siendo peligro en todos: ningún acento se le parece.

## Los doce

| Tema | Tono | Material | De dónde viene |
| --- | --- | --- | --- |
| Urushi | oscuro | laca | Laca negra pulida con filo de oro |
| Aizome | oscuro | tela | Algodón teñido de índigo y puntada sashiko |
| Raku | oscuro | cerámica | Barro ahumado, esmalte cuarteado y cobre |
| Koke | oscuro | tinta | Musgo a la sombra |
| Fuji | oscuro | tinta | Glicina de noche |
| Yoru | oscuro | tinta | Lámpara baja: poca luz y casi nada de azul |
| Shinkai | oscuro | laca | Agua profunda bajo una superficie en calma |
| Matcha | claro | papel | Té molido sobre papel verde pálido |
| Sakura | claro | papel | Papel rosado y ciruela |
| Seiji | claro | cerámica | Celadón: esmalte verde azulado y cuarteado fino |
| Yuki | claro | acero | Nieve: blanco frío, líneas exactas |
| Shirokuro | oscuro | acero | Alto contraste: texto a 7:1 o más |

## Trabajo

Cada punto lleva una prueba que falla sin el cambio.

1. **Una sola lista.** Un catálogo ordenado (identificador, nombre, descripción y
   tonos de terminal) compilado a QML y a Rust. Un tema nuevo no obliga a tocar
   código. La prueba busca listas escritas a mano y falla si vuelve a haber una.
2. **Tres materiales nuevos** en `CortetsuInkPanel`: laca, tela y cerámica.
   Estáticos, sin animación ni sombreador propio, como los tres que hay.
3. **Los doce temas** en shell, Hyprland, Kitty, GTK y Qt.
4. **Terminal legible.** Los tonos 1 a 6 y 9 a 14 llegan a 4,5:1 sobre el fondo en
   los quince temas, también en los tres antiguos.
5. **Iconos.** `CortetsuIcon` aplica relleno, peso y tamaño óptico. El relleno
   significa «elegido» o «encendido» y nada más. Familia y peso salen del tema.
6. **Galería.** Una muestra grande del tema elegido, con sus datos y sus dos
   acciones, y debajo todos los temas en pequeño, con filtro por tono. Elegir solo
   mira; probar y aplicar son botones.
7. **Documentación**: `docs/THEMING.md`, `DESIGN.md` y esta página.

## Límites

- Texto a 4,5:1, texto secundario a 5,5:1 e indicadores a 3:1 en los quince.
- Ink, Washi y Kurogane conservan sus colores y su geometría; solo cambian los
  iconos y la terminal. Una excepción: Ink en modo claro usa ahora las opacidades
  pensadas para un fondo claro, que antes solo recibía Washi.
- El tema activo de Dilan y sus preferencias no se tocan.
- Sin fuentes, dependencias ni procesos nuevos. Las texturas nuevas pesan menos de
  130 KB cada una.
- Memoria y reposo se miden antes y después. Cada combinación de ejes abre otra
  fuente, así que el tamaño óptico se agrupa en pocos valores.
- Nada de `.codebase-memory/`, `CLAUDE.md` ni reglas aflojadas para que algo pase.

## Hecho cuando

- Los quince temas se han renderizado y mirado uno por uno, en las superficies
  compartidas y en Ajustes, y no hay texto cortado ni ilegible.
- Pasan el linter de diseño, las pruebas nativas, las de QML, `cortetsu test` y
  `check-docs.py`; revisión thermos sin hallazgos abiertos; CI 5/5.
- Se puede volver atrás: antes de un `cortetsu rollback` a una versión sin estos
  temas hay que elegir Ink, Washi o Kurogane.

## Estado

Publicado el 2026-12-25 (`6171c694` a `451a0b1c`) e instalado el mismo día; ya en
reposo, el shell queda en 7 despertares por segundo.

| Comprobación | Resultado |
| --- | --- |
| Contraste de Ajustes, 42 combinaciones de tema y condición | sin fallos |
| Páginas de Ajustes, 1176 capturas; superficies compartidas con GL, 15 temas | miradas por muestreo en los doce nuevos |
| `cortetsu realm qa` con Urushi y con Seiji | 835 comprobaciones cada uno, sin fallos |
| Pruebas anidadas en Hyprland | sin fallos |
| Memoria del shell en realm, siete arranques de cada versión | 333 MiB antes y 329 después de media; entre arranques varía más de 80 |
| CPU en reposo, 30 s | 4 o 5 tics en las dos |
| Revisión independiente | un hallazgo bloqueante, las cápsulas de los tres temas antiguos, revertido |

Lo que la revisión anotó y se deja: el material se compara por número
(`materialStyle === 2`) en una decena de archivos, y la muestra grande y la
pequeña repiten una función de tres líneas.
