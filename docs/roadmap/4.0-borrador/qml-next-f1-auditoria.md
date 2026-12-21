# QML Next Generation · Fase 1: auditoría y reconciliación

Plan de referencia: «03-QML-NEXT-GENERATION.md» (Drive, 2026-12-07). Su fase 1 pide verificar versiones, inventario, duplicados, deuda y una línea base reproducible sin rehacer lo verificado. [F0-inventario.md](F0-inventario.md) ya cubre la matriz de Noctalia, la reconciliación con el código, el reposo de CPU y wakeups, el perfil de heap y THP. Este documento añade solo lo que F0 no tenía. Base: `main` en `4086ef77`, 2026-12-09.

## Plataforma real

| Componente | Versión instalada | Nota |
|---|---|---|
| Qt | 6.12.1 (`qt6-base`, `qt6-declarative`, `qt6-wayland`, `qt6-shadertools`, `qt6-svg`, `qt6-multimedia`) | — |
| Quickshell | `quickshell-git` 0.3.2.r11 (9b0f339), compilado contra Qt 6.12.1 | Sin el aviso «built against Qt» en el journal. **La CI usa otro binario:** `quickshell 0.3.2-1` del repositorio, anclado al snapshot `2026/11/22` con Qt 6.12.0 ([TESTING.md](../../TESTING.md)). Un fallo solo local o solo en CI puede venir de esa diferencia. |
| Hyprland | 0.57.2 (Lua) | `docs/KEYBOARDS.md` y `docs/connectivity/VALIDATION.md` citan 0.56.x como versión de sus pruebas; son registros históricos, no requisitos. |
| GPU | AMD Radeon 740M (amdgpu, dibuja el escritorio) y RTX 3050 Laptop (nvidia 620.85.02) | La NVIDIA está en runtime `suspended` en reposo. Ningún banco debe llamar a `nvidia-smi`: la despierta. |
| Kernel | 6.18.67 LTS en uso; 7.3.8 instalado | 7.3.8 multiplicó por 5 el tiempo de CPU por fotograma en un juego Proton (14 frente a 79 FPS); la sesión sigue en LTS hasta una versión posterior. |
| Resto | Mesa 26.3.1, PipeWire 1.6.12, NetworkManager 1.58.1, BlueZ 5.88, UPower 1.91.5, power-profiles-daemon 0.30, Rust 1.100.1, Go 1.27.4 | — |

Tecnología gráfica en uso: `QtQuick.Shapes` en 8 archivos, `MultiEffect` en 3, `layer.effect` en 5; ningún `ShaderEffect` propio. La fase 2 evalúa más solo con beneficio medido.

## Duplicados

Barrido de los binarios que lanza más de un archivo QML (`startup-components.json`) y de los nombres de QML repetidos.

| Hallazgo | Veredicto |
|---|---|
| Avisos de Arch Security en el actualizador nativo y como integración opt-in INT-DEV-07 | **Duplicado real**, retirado en `4086ef77`. |
| `CortetsuIcon`, `CortetsuStateLayer`, `CortetsuSurface`, `CortetsuText` en `modules/` y `components/` | Icon y StateLayer de `modules/` ya son adaptadores sobre `components/` (StateLayer solo cambia opacidades y radio). **Surface y Text son dos implementaciones divergentes** (colores de borde y hover, `transparencyFactor` por pantalla, animación de color, `PlainText`). Unificarlas es trabajo de la fase 2 (Foundation): cambia el aspecto de todas las superficies que las usan desde `modules/`. |
| `cortetsu-hardware-probe`, `cortetsu-keybinds`, `cortetsu-scheme`, `cortetsu-system-update`, `cortetsu-orbital` desde varias vistas | Subcomandos distintos o vistas bajo demanda del mismo owner; sin duplicación. |
| `cortetsu-nvibrant status` desde `Nvibrant.qml` e `IdleMonitors.qml` | Dos usos con motivos distintos: el valor para Ajustes y las salidas que restaurar tras reanudar. Ninguno sondea en reposo. |
| `hyprctl -j` desde `CortetsuHypr.qml` y `Lock.qml` | Cosas distintas: `Lock.qml` sondea `hyprctl -j devices` cada 2 s solo mientras está bloqueado, para Bloq Mayús, Bloq Num y la distribución. |
| `Content.qml` y `Wrapper.qml` en 14 y 16 módulos | Convención por superficie, no duplicación. |

**Registro de arranque desfasado (corregido en esta fase).** `startup-components.json` decía que `Cpu.qml` y `Storage.qml` lanzan `sh -c`, cuando hace tiempo que usan `cortetsu-hardware-probe --cpu-temp` y `df` sin shell. El validador lo dejaba pasar porque buscaba el nombre del binario como subcadena: `sh` aparece en casi cualquier archivo. Ahora exige el binario (`argv[0]`, no los argumentos) como literal completo o como final de una ruta literal (`test-startup-inventory.py`); con esa regla solo fallaban esas dos entradas.

## Deuda visual

- `qml-design-lint.py --strict`: 0 hallazgos en 428 archivos, con 47 excepciones justificadas en línea (24 de ellas `motion-layout-property`). Cubre color, radio, duración y movimiento.
- **Geometría, sin cubrir hasta ahora:** `scripts/verification/qml-geometry-debt.py` cuenta los tamaños, márgenes y espaciados escritos como número en lugar de token. Hay al menos 591 literales en 138 archivos frente a 770 bindings con token, un 43 % literal. Es un suelo: no cuenta varias propiedades en una línea ni literales dentro de expresiones. Los módulos con más literales son settings (75), hardware (71), launcher (55) y lock (47). Excluye `theme/`, `tests/` y `fixtures/` como el lint, y los tamaños de fuente; `test-qml-geometry-debt.py` fija la regla. Es la métrica de avance de la fase 2, no un gate: algunos literales son correctos (la caja de un glifo, una línea de un píxel).

## Componentes y variantes: lo que ya existe

| Propuesta del plan | Existe en el repo | Consecuencia |
|---|---|---|
| Registro de componentes (fase 3) | `modules/SurfaceRegistry.js`, inventario canónico de superficies con tipo, exclusividad, teclado y guarda de pantalla completa, verificado por `test-cortetsu-surface-registry.py` | El registro de variantes amplía esta tabla; no se crea otro. |
| Variantes visuales | `materialStyle` (token global con tres estilos de material) | Es el precedente de una variante persistida y compartida por todas las superficies. |
| Alt+Tab «Tejido» | `modules/switcher/` (`SwitcherSurface`, `SwitcherStrip`) | Hay una sola variante; «Clásico» no existe todavía. |
| Hub 2.0, Orbital 2.0 | Generaciones ya instaladas (`BottomHub`, Orbital) | Los nombres «Hub 2.0» del plan son las mismas superficies; no se abren de nuevo sin evidencia. |

## Línea base

**Arranque y recarga** (journal de `cortetsu-shell`, 14 días, de «Launching config» o «Reloading configuration» a «Configuration Loaded»):

| Medida | n | Mediana | p95 | Mín–máx |
|---|---:|---:|---:|---|
| Arranque en frío | 20 | 1,36 s | 1,63 s | 1,00–1,78 s |
| Recarga suave | 4 | 0,96 s | 1,16 s | 0,72–1,77 s |

**GPU en reposo.** `idle-baseline.py` mide ahora la GPU solo por sysfs: `igpu_busy_pct` (`gpu_busy_percent` de las tarjetas amdgpu despiertas, todo el escritorio; leer una Radeon suspendida la despertaría) y `dgpu_awake_pct` (porcentaje de muestras con la NVIDIA despierta).

**Corrida del 2026-12-09: no concluyente.** n = 5 × 60 s, sin reiniciar antes el shell, con carga en paralelo: indexado de codebase-memory, Brave y un contenedor.

| Métrica | Mediana | p95 | Mín–máx |
|---|---:|---:|---|
| CPU del shell (ms/min) | 394 | 641 | 230–641 |
| Wakeups/s | 126 | 152 | 18–152 |
| Heap propio de `qs` (MiB) | 223 | 223 | 208–223 |
| iGPU ocupada (% del escritorio) | 29 | 48 | 8–48 |
| NVIDIA despierta (% del tiempo) | 0 | 0 | 0–0 |
| Procesos lanzados | 0 | 0 | 0–0 |

La CPU del shell cuadruplica la corrida válida de F0 (97 ms/min), por encima del umbral de 150. **Es un indicio, no una regresión demostrada:** la corrida incumple las condiciones de F0 (shell recién reiniciado, 5 min de asentamiento, sin cargas), aunque cumple su regla de estabilidad (p95 ≤ 2 × mediana). Para confirmarlo o descartarlo:

```bash
cortetsu shell restart
```

```bash
scripts/verification/idle-baseline.py -n 5 --seconds 60
```

Ejecuta el segundo comando 5 minutos después del primero, con el escritorio quieto. Si la mediana sigue por encima de 150, el siguiente paso es atribuir el consumo: fondo Orbital animado, integraciones activas o el stream de eventos.

**Corrida válida del 2026-12-10.** Shell recién reiniciado, 5 min de asentamiento, sin uso del equipo; n = 5 × 60 s. Cumple la regla de estabilidad.

| Métrica | Mediana | p95 |
|---|---:|---:|
| CPU del shell (ms/min) | 123 | 163 |
| Wakeups/s | 27 | 30 |
| Heap propio de `qs` (MiB) | 183 | 184 |
| iGPU ocupada (%) | 0 | 0 |
| NVIDIA despierta (%) | 0 | 0 |
| Procesos lanzados | 0 | 0 |

Ambos umbrales de F0 se cumplen: 123 ≤ 150 ms/min y 27 ≤ 60 wakeups/s. Los 394 ms/min de la primera corrida venían de las cargas en paralelo; no hay regresión. Esta es la línea base de la fase 2.

Sin medir en esta fase: la latencia de apertura y la fluidez a 144 Hz. Abrir superficies en la sesión real roba el teclado, así que se miden en el arnés anidado o en QA física. Siguen como referencia las cifras de [PERFORMANCE.md](../../PERFORMANCE.md).

## Para la fase 2

1. Unificar `CortetsuSurface` y `CortetsuText` en una sola implementación, eligiendo el comportamiento de `components/` (transparencia por pantalla, `PlainText`), y comprobar el aspecto en los tres temas.
   **Hecho (2026-12-10).** `modules/CortetsuSurface.qml` y `modules/CortetsuText.qml` son ya adaptadores de una línea sobre `components/`, como `CortetsuIcon`. Se conservan porque QML resuelve un nombre por el último `import` de directorio explícito (el directorio propio va el último): 51 archivos tomaban `CortetsuText` y 17 `CortetsuSurface` de `modules/`. Esos archivos ganan la transparencia por pantalla, el anillo de foco de 2 px, el contorno en reposo más visible y `PlainText`; el último evita que un texto externo, como el mensaje de polkit o el título de una ventana, se interprete como HTML. Ningún llamador usaba `danger` sobre la superficie, así que el tinte de peligro en reposo que solo tenía la copia no afecta a nada.
2. Bajar la proporción de geometría literal, empezando por settings, hardware y launcher.
   **Primer tramo hecho (2026-12-10), sin cambio visual con los valores compilados: de 591 literales (43 %) a 535 (39 %).** Los 52 márgenes, rellenos y espaciados que valían exactamente 4 (la unidad de la rejilla), 8, 12, 16 o 24 usan ya `spacingUnit`…`spacingSpacious`, incluidos los márgenes interiores de miniaturas e insignias; los dos iconos de imagen de 22 px usan `iconMediumPx` (la bandeja el de `CortetsuDesign`, como `CortetsuIconBadge`; `SelectableRow` el de `CortetsuTypography`, el mismo que su glifo, y su `sourceSize` es ahora el doble del token). Ningún tema redefine esos cinco espaciados ni el tamaño de icono: los únicos tokens de geometría que varían por tema son `spacingSection`, `controlHeight` y `rowHeight`, y aquí no se usan. Tampoco los acepta la preferencia de usuario (`ThemePreferences.js`, `sanitise`), así que solo cambiarían al recompilar `ui.toml`. Por eso los 32 no pasan a `spacingSection`, que vale 24, 32 o 40 según el tema.
   **Segundo tramo hecho (2026-12-10), con cambio visual deliberado y medido contra la línea base del punto 3: de 535 literales (39 %) a 414 (30 %).**
   - Espaciados: 111 márgenes, rellenos y espaciados de layout fuera de la rejilla de 4 px pasan al token más cercano, con los empates hacia arriba: 2, 3 y 5 → `spacingUnit`; 6, 7 y 9 → `spacingCompact`; 10, 11 y 13 → `spacingStandard`; 14, 15, 17 y 18 → `spacingComfortable`; 22 → `spacingSpacious`. Esos tokens no varían por tema, así que el cambio es de 1–2 px y igual en los tres; por ejemplo, el hueco entre teselas de fondos baja de 10 a 8 y las pilas título/detalle pasan de 2 a 4.
   - Alturas: los controles reales siguen `controlHeight` y pasan a medir 30 en kurogane y 38 en washi (36 en ink, sin cambio): `CortetsuMenuItem`, `OrbitalField`, los chips del selector de área y del overview y los botones redondos de `WindowCard`. Las filas `SelectableRow` y la regla de `PowerAutomationPage` siguen `rowHeight` (44 / 58). La franja de categorías de fondos se queda en 36: sus chips son `CortetsuButton` compactos de 32 fijos y a 30 se recortarían.
   - Exclusiones deliberadas, que la métrica sigue contando: márgenes decorativos de ≤ 3 px (barras de acento, sombras, insignias de esquina), márgenes negativos, posiciones mayores de 24, las barras de gráfico (`SignalBars`, la de `NetworkDetailPanel`), la barra de selección de `ClipboardItem` y los archivos del BottomHub, cuyo hueco visible entre píldoras es el espaciado de 2 más dos márgenes de 3, es decir, 8.

   Pendiente, porque pide tokens nuevos en `platform-rs` y en DESIGN.md:
   - **Hecho (2026-12-11): dos tokens nuevos, `tabHeight` y `twoLineRowHeight`** (`ui.toml` › `[density]`, 40 y 56 en ink; 34 y 48 en kurogane; 42 y 62 en washi, siempre 4 px sobre `controlHeight` y `rowHeight`). Los usan `CortetsuTab`, `CortetsuTabBar`, `NexusRow`, `LauncherSide`, la tira y los discos de Hardware, los lugares del selector de archivos, `StartupPage`, `OverviewPage`, `DeviceListPanel` y `NetworkListPanel`. Las otras alturas de 40 (iconos, miniaturas, gráficos) son cajas propias y se quedan.
   - Nombrar el invariante del BottomHub (hueco 2 + 2 × 3) y marcar las exclusiones decorativas para que la métrica las separe de la deuda real.
   - Tamaños de cajas propias de una superficie (anchos de 300–760, miniaturas, insignias): son correctos como literal o como propiedad con nombre en su componente; un token global no aporta.
   - La métrica no cuenta `x:`/`y:` ni literales dentro de expresiones, así que hay posiciones de 12 (`LockCard`, `WorkshopBrowser`) que siguen siendo literales sin aparecer en la cifra.
   **Pulido de detalles (2026-12-10).** Para encontrar lo descentrado o lo que se sale de sus márgenes sin revisar capturas una a una, el shell se audita a sí mismo: `components/LayoutAudit.js` recorre los elementos visibles de cada ventana registrada por `CortetsuSurface` y `cortetsu-shell layoutAudit` devuelve los hallazgos en JSON. Hay cuatro reglas:
   - texto sin elisión más ancho que su caja;
   - texto o imagen que pasa del borde de su contenedor pintado;
   - contenido descentrado en una píldora (16–48 px de alto, radio completo; en horizontal solo si la píldora abraza su contenido);
   - una celda cortada en el borde de una tira horizontal desplazable.

   Lo que está dentro de un `Flickable` no se juzga, porque está hecho para desplazarse. `cortetsu realm qa` lo ejecuta con cada captura: un hallazgo es un FAIL y el JSON queda junto a la imagen. Se cubre con `tests/qml/surfaces/tst_LayoutAudit.qml` y `test-cortetsu-realm.sh`.

   La primera pasada, en los tres temas sobre todas las superficies, los popouts, las páginas de Hardware y las categorías de Ajustes, encontró tres defectos, y los tres están corregidos:
   - La insignia «Seleccionada» de `WindowCard` medía su ancho sin el icono y el texto quedaba alto.
   - En la tira de Hardware, «Gaming» quedaba cortado en el borde: `CortetsuTab` gana `compact` y las once páginas caben.
   - En Ajustes rápidos, la tarjeta Energía recortaba su estado («Alimentación e…») a 112 px. Ahora tiene dos filas: el estado arriba y el selector de perfil a todo el ancho.

   El auditor no ve lo que no está en una ventana con `CortetsuSurface` ni lo que no está abierto en el momento de la llamada.
3. Repetir la línea base válida antes de cualquier cambio visual, para tener con qué comparar.
   **Hecho (2026-12-10) sobre `2b07418b`**, instalado con `cortetsu install`, shell reiniciado, 5 min de asentamiento, sin uso del equipo; n = 5 × 60 s. Cumple la regla de estabilidad. Es la referencia para los cambios visuales que siguen.

   | Métrica | Mediana | p95 | Corrida del 2026-12-10 sobre `4086ef77` |
   |---|---:|---:|---:|
   | CPU del shell (ms/min) | 99 | 112 | 123 |
   | Wakeups/s | 37 | 38 | 27 |
   | Heap propio de `qs` (MiB) | 182 | 184 | 183 |
   | iGPU ocupada (%) | 70 | 70 | 0 |
   | NVIDIA despierta (%) | 0 | 0 | 0 |
   | Procesos lanzados | 0 | 0 | 0 |

   Los umbrales de F0 se cumplen (99 ≤ 150 ms/min, 37 ≤ 60 wakeups/s). La iGPU no es comparable: mide todo el escritorio y la única ventana visible era la app de Claude, que redibujaba sin parar mientras esperaba la medición (Hyprland al 5–7 % de CPU, sin fondo animado ni otro monitor; la CPU del shell no se movió). Los 10 wakeups/s de más quedan sin atribuir y dentro del umbral. Para que la iGPU sirva al comparar, la próxima corrida debe dejar visible un espacio de trabajo vacío.

## Fase 3: registro de variantes

**Primera variante hecha (2026-12-10): el mini OSD flotante.**

- **Registro.** `modules/SurfaceRegistry.js` gana una tabla de componentes con variantes; no se crea otro registro. Cada entrada nombra sus variantes y la de reserva. Empezó con `miniOsd`, con `capsule` (reserva) y `floating`. Una variante entra en la tabla solo si cambia algo real: forma, posición o información.
- **Estado compartido.** Las dos variantes heredan de `osd/MiniReading.qml` el nivel, el tono, el icono, el texto y el nombre accesible, y dibujan el mismo icono o portada (`osd/MiniGlyph.qml`). Cada variante solo dibuja su forma: `MiniSlider` es la cápsula de arriba en el centro con el nombre de lo que cambia, y `MiniFloating` es una losa vertical en el borde derecho. La losa muestra el nivel subiendo desde abajo; un estado (micrófono, perfil, multimedia) se muestra con su icono y una palabra. Dueño, configuración y tokens son los mismos para las dos.
- **Solo existe la elegida.** `drawers/Panels.qml` la carga en un `Loader` siempre activo y síncrono: se construye con la ventana, no al mostrarse, y el primer fotograma sigue siendo de un vsync. Elegir otra la reconstruye una vez. Se coloca con `x`/`y`, no con anclas que dependan de la variante: anclas arriba y en el centro, mantenidas a la vez durante una actualización, fijaban la altura del `Loader`, y la losa siguiente heredaba toda la altura de la pantalla. Al arrancar se carga la cápsula antes que las preferencias, así que ocurría siempre. `test-cortetsu-first-frame-contract.py` prohíbe esas anclas y `test-cortetsu-osd-variants-runtime.py` reproduce el cambio.
- **Persistencia.** `preferences.json` guarda `variants: {schema: 1, choices: {...}}`. La reserva no se guarda. Al leer:
  - un mapa plano, el esquema 0, se migra;
  - una variante o un componente que ya no existen se descartan y se vuelve a la reserva;
  - un esquema más nuevo se conserva tal cual hasta que se elige otra variante.

  `platform-rs` emite el valor por defecto y `parity.py` lo comprueba.
- **Vista previa reversible.** Ajustes › Indicadores › «Estilo del indicador» muestra cada variante real a media escala sobre una pantalla en miniatura. Se maneja con flechas, Espacio o clic, tiene Restablecer y un botón «Probar» que muestra el OSD real en la pantalla activa.
- **Añadir una variante.** El registro valida los nombres; no construye nada. Una variante nueva añade su entrada en el registro, su `Component` y su colocación en el anfitrión (`Panels.qml`, `SwitcherSurface.qml`), y su opción en el selector de Ajustes. La losa crece con la escala de texto y se aparta a la izquierda del centro de notificaciones y de las tarjetas cuando la taparían.
- **Selector común.** `settings/controls/VariantPicker.qml` dibuja cualquier componente: una `CortetsuChoiceCard` por variante con la variante real a escala sobre una pantalla en miniatura, grupo de radio con flechas, Restablecer y, si la variante puede mostrarse sin más, «Probar». Si «Probar» no puede mostrar nada (pantalla completa, centro de control abierto, sin pantalla con foco), lo dice debajo. `CortetsuChoiceCard` gana una ranura de vista previa; sin ella conserva su altura de tarjeta de esquema.
- **IPC.** `variants list|get|set` para cualquier componente; `miniOsd preview|isShown`.
- **Reversión.** Una generación anterior ignora `variants` y muestra la cápsula. Al guardar, la escribe sin esa clave, así que al volver a esta generación también se ve la cápsula.

`LayoutAudit` mide ahora los elementos escalados por su tamaño dibujado; antes, la vista previa a media escala daba un falso desbordamiento. `test-cortetsu-osd-focus.sh` no podía fallar: `! grep` no detiene un script con `set -e`.

**Segunda variante hecha (2026-12-10): Alt+Tab «Clásico».** Es el segundo componente del registro (`switcher`: `strip` «Tejido», `icons` «Clásico»). Clásico dibuja los iconos en filas y el título de la elegida, sin capturar ninguna ventana; lee y mueve la misma selección que la tira. Está en Ajustes › Overview › Alt+Tab y descrito en [SWITCHER.md](../../SWITCHER.md). `test-cortetsu-switcher-runtime.py --variant icons` recorre con él todo el flujo real de teclado y puntero en un Hyprland anidado, y `test-cortetsu-switcher-variants-runtime.py` la vista de una a cuarenta ventanas.

`cortetsu realm qa` captura y audita en cada ronda cada variante del mini OSD (con un nivel y con un estado) y cada variante de Alt+Tab sobre dos ventanas de prueba, y termina en los valores por defecto.

**Tercera variante hecha (2026-12-10): OSD «Mínima».** Cierra la fila del OSD del plan (`miniOsd`: `capsule`, `floating`, `minimal`). `osd/MiniMinimal.qml` es una píldora pequeña con el icono y la cifra, donde va la cápsula (arriba en el centro, o abajo si la pantalla lo pide) y empuja los paneles como ella. La propia píldora es el medidor: un nivel la llena desde la izquierda en su tono; un estado es su icono y una palabra, sin relleno. El nombre del dispositivo o de la pista queda solo en el nombre accesible, y la portada se cambia por el icono. Su ancho es uno por tipo, para que no salte al cambiar el nivel. Con tres tarjetas, cada vista previa del selector se encoge si no cabe en su pantalla en miniatura, a lo ancho o a lo alto. `tst_MiniMinimal.qml` y `test-cortetsu-osd-variants-runtime.py` la cubren, y `realm qa` la captura en cada ronda sin cambios porque recorre `variants list`.

**Cuarta variante hecha (2026-12-10): avisos «Compactos».** Tercer componente del registro (`notifications`: `standard` «Completos», `compact` «Compactos»). No es otra tarjeta: `notifications/Notification.qml` gana una densidad (`compact`, y `dense` mientras no está abierta), porque la tarjeta lleva el bloqueo, el hover, las acciones, el progreso y los controles multimedia, y copiarla duplicaría todo eso. Compactos deja el título en una línea y el emisor con el mensaje en otra, y guarda la imagen y las acciones para cuando se pasa el puntero, se enfoca (ella o uno de sus botones) o se abre; abrirla muestra la tarjeta completa, y un aviso crítico es siempre completo. Con el teclado en un botón, el aviso tampoco caduca: antes solo contaba el foco de la tarjeta. Solo afecta a los avisos emergentes: el historial del centro sigue con la tarjeta completa. El selector la muestra con dos avisos reales de muestra; sus vistas previas ya no reciben el puntero (`enabled: false` en `VariantPicker`), así que un clic sobre ellas elige la tarjeta. Descrito en [NOTIFICATIONS.md](../../NOTIFICATIONS.md).

**Quinta variante hecha (2026-12-11): Barra «Compacta».** Cuarto componente del registro (`bar`: `standard` «Normal», `compact` «Compacta»). La barra de Cortetsu es el Hub, así que esta variante es su densidad, no otra barra. Se diferencia en lo que el plan pide (forma e información): el Hub toma 46 px del borde en vez de 60, con controles de 36 px y el reloj en una línea, sin la fecha. «Separación» ya cambiaba el aire entre islas; esto cambia el grosor. Decisiones de diseño:
- **36 px y no menos.** DESIGN.md fija 36 px como objetivo de clic mínimo; Compacta lo respeta en cada control (la prueba lo mide). Es densidad de herramienta para quien quiere más alto útil, sobre todo en el portátil.
- **Un solo juego de islas.** `modules/HubMetrics.js` devuelve los tamaños de cada densidad y todos los segmentos los leen de ahí; la Normal sigue atada a `rowHeight`. La elección se lee en un solo sitio, `CortetsuConfig.compactHub`. No se duplicó ningún segmento (Ponytail), y las dos densidades no pueden desalinearse isla por isla.
- **Los paneles lo siguen.** `HubMetrics.reserve` resta del hueco reservado lo que adelgaza el Hub; lo leen `drawers/Panels.qml`, los widgets de escritorio y los popouts del Hub, para que nada quede flotando 14 px por encima.
- Selector en Ajustes › Hub › Disposición con el Hub real a escala abajo de la pantalla en miniatura (`HubSample.qml`, que servirá también para la forma del Hub). `realm qa` recorre las dos densidades y comprueba que la compacta es más delgada; `bottomHub inspect` da el grosor.

**Sexta variante hecha (2026-12-11): Hub «Clásica».** Quinto componente del registro (`hub`: `islands` «Islas», `band` «Clásica»). De las tres formas que el plan proponía (clásico, modular, flotante), la flotante ya es la de hoy, con las islas sueltas, y la modular repetía lo que ya hacen «Separación» y el orden de grupos. La clásica es la única que cambia la forma de verdad: una banda continua a lo largo del borde con los grupos dentro, como una barra de escritorio de siempre. Decisiones de diseño:
- **Las islas no se mueven.** La banda se dibuja detrás y cada isla deja de pintar su fondo (`CortetsuIsland.banded`), pero conserva sitio, tamaño y sus estados de hover, foco y popout abierto. Por eso anclaje, separación, orden, densidad, popouts y tooltips no cambian, y la prueba comprueba isla por isla que coinciden con el Hub en islas.
- **Una sola pieza de material.** La banda es la misma `CortetsuIsland`: hereda transparencia, borde, sombra y escala de material. Va del primer grupo visible al último: con los grupos repartidos ocupa todo el borde y en una esquina solo envuelve los grupos (como `HubAnchor.footprint`). Sin grupos no hay banda. Su grosor es el de la isla más alta más los 2 px que se inclina una isla enganchada, y no toma más borde que las islas. Lee dónde se dibujan las islas y no adónde van: una isla que planea a su sitio nuevo (una aplicación que se cierra en un Hub de esquina) no se sale de la banda.
- **La banda recibe el puntero.** Entra en la máscara de entrada del Hub: un clic entre dos grupos cae en la banda y no en la ventana de debajo, como en cualquier barra.
- Funciona en los cuatro bordes, con las dos densidades y con las tres «Separación» (la prueba cubre abajo, arriba, los dos laterales, las dos esquinas de abajo, compacta también en lateral, y el planeo). El selector está en Ajustes › Hub › Disposición (`HubShapePicker.qml`, con `HubSample`). `realm qa` recorre las dos formas y `bottomHub inspect` informa de `banded`.

**Séptima variante hecha (2026-12-11): lanzador «Clásico».** Componente `launcher` del registro (`standard` «Completo», `classic` «Clásico»). «Completo» es un escritorio de aplicaciones: cuadrícula, categorías, favoritos aparte y, en pantallas anchas, navegación y columna lateral. «Clásico» es para quien abre, escribe y pulsa Enter: una columna estrecha con el buscador y una lista de filas de 44 px, los favoritos delante, por nombre, y el resto según «Ordenar», sin categorías, columnas ni sondas del sistema (se cargan con `Loader` solo en «Completo»). Es la misma vista (`launcher/Content.qml`, `AppList.qml`) con otra densidad, así que la búsqueda, los comandos, el menú de aplicación y el selector de fondos no se duplican. La paleta conserva sus categorías, y emojis, esquemas y fondos conservan su cuadrícula. Las vistas previas del selector son dibujos y no la vista real, porque esta toma el teclado y lee la máquina al construirse. Descrito en [LAUNCHER_MIGRATION.md](../../LAUNCHER_MIGRATION.md).

**Octava variante hecha (2026-12-11): bloqueo «Clásico».** Componente `lock` del registro (`standard` «Escena», reserva; `classic` «Clásico»), en Ajustes › Energía y batería › Pantalla de bloqueo. Escena responde a «qué pasa mientras no estoy»; Clásico solo a «qué hora es y quién entra»: un reloj del doble de tamaño, la fecha, el usuario y la contraseña, con la batería abajo a la derecha. No tiene cielo, marca, música, avisos, burbujas ni tarjetas de uso, así que tampoco arranca sus sondas de CPU, GPU, disco y red, y no deja avisos a la vista de quien mire la pantalla. Conserva Apagar, Reiniciar y Cambiar de usuario. Es la misma `lock/LockCard.qml` con `classic`: el campo, los puntos, Bloq Mayús, el rechazo y la aceptación no se duplican, y lo que Clásico no dibuja está en un `Loader` inactivo. `Pam.qml`, `Lock.qml` y la liberación no conocen las variantes; solo `LockSurface` lee la preferencia. No hay «Probar»: bloquearía la sesión, y las vistas previas son la tarjeta sin su escena diferida. La marca no aparece, así que en Clásico el estado de la autenticación lo dan el candado, el borde del campo y el texto (ADR-008 sigue valiendo donde hay marca). `test-cortetsu-lock-variants-runtime.py` la cubre con un PAM falso y `test-lock-surface-nested.py --variant classic` bloquea con la superficie real (que se dibuje Clásico se comprueba en su captura, `--shots`).

Con esta quedan hechas las cuatro variantes de la fase 3 que faltaban: Barra, Hub, Launcher y Bloqueo.

**Verificación de Bloqueo «Clásico» (2026-12-14).** Al verificarla apareció una fuga anterior a la variante: un `ServiceUse` creado dentro de un `Loader` asíncrono cuenta si `active` cambia antes de completarse, y si la incubación se corta (desbloquear, o cambiar a Clásico, a los pocos ms de bloquear) Qt lo destruye sin `Component.onDestruction`, así que las sondas de CPU, GPU, memoria, disco y red seguían tras desbloquear (3 de 200 ensayos). `ServiceUse` ya no cuenta hasta completarse (`tst_ServiceUse.qml`, que falla con el código anterior). La prueba de variantes del bloqueo cubre además las sondas, Bloq Mayús y los estados de PAM en Clásico.

## Fase 4: Next Generation UI

Reconciliación del 2026-12-14 sobre `main` en `db8c1a3c`, solo diagnóstico. Fuentes: el plan de Drive (fase 4), [Hub 2.0](../hub-2.0/ESPECIFICACION.md), [Settings 2.0](../settings-2.0/MATRIZ_COMPARATIVA.md), [Orbital 2.0](../orbital-2.0/ESTADO.md), las [referencias 3.0](../cortetsu-3.0/REFERENCIAS_END4_CAELESTIA_NEBULA.md), [qml-surface-inventory.md](../../architecture/qml-surface-inventory.md) y la matriz Noctalia r1 (`estado-fases.py --check` en verde). El índice de Codebase Memory es del 2026-12-04 y no ve las variantes de la fase 3, así que todas las citas salen de leer la fuente directamente.

**Lectura de la escala.** El estado mide la superficie que existe hoy; «Cubierto» y «Falta» miden el objetivo de la fase 4. Una superficie puede estar VERIFIED y aun así quedarle parte del objetivo. No se repiten los inventarios cerrados de F0, de la fase 1 ni de la tabla de superficies.

**Reconciliación de nombres.** «Bar Next» y «Hub 2.0» son la misma superficie: la barra de Cortetsu es el Hub (fase 3, quinta variante), y «Hub 2.0» ya es una generación cerrada (`DONE`, 2026-12-04). Las dos filas se trabajan juntas como **Hub Next**. «Settings 2.0» también está cerrado; lo que queda del objetivo pasa a **Settings Next**. El resto de nombres no choca con nada.

**Cierre (2026-12-20).** Las siete superficies de la fase 4 están implementadas en `main` y sus pruebas corren en el gate y en la CI. La geometría queda en 331 literales (26 %): son casi todos medidas propias de cada caja, sin token que les corresponda. `qml-geometry-debt.py` cuenta aparte los 131 de la copia medida de Wallpaper Engine (archivos que importan `WeTheme.js`) y los 21 ornamentales (márgenes negativos o de hasta 3 px); la mayor parte de la bajada desde 498 viene de esa separación y solo 8 literales cambiaron de valor. La superficie `utilities`, que nunca se dibujaba, se retiró: sus acciones viven en el OSD completo. La biblioteca de juegos quedó descartada ([ROADMAP.md](../../ROADMAP.md#fuera-de-alcance)).

**Deuda de geometría el 2026-12-14** (`qml-geometry-debt.py`): 400 literales en 129 archivos, el 29 % frente al 43 % de la fase 1. Por módulo: settings 64, lock 33, bar 20, launcher 18, osd 17, notifications 3, desktop 2. `qml-design-lint.py --strict` da 0 hallazgos en 446 archivos.

### Barra/islas y Hub → Hub Next

| | |
|---|---|
| Estado | **VERIFIED**. BottomHub VERIFIED en el inventario de superficies; Hub 2.0 `DONE`; variantes Compacta y Clásica (banda) verificadas el 2026-12-14. |
| Cubierto | Píldoras de radio completo (`74c9ec45`). Geometría por densidad en `modules/HubMetrics.js`. Ocho anclajes, punto libre y modo de edición (movible). Orden, separación y posición por pantalla (`ScreenPrefs.js:16-30`). Segmentos opcionales (`BottomHubSection.qml:131-153`). Forma islas o banda (`SurfaceRegistry.js:133`). |
| Falta | **Redimensionable:** solo hay dos densidades fijas (46 y 60 px). **Distribución adaptable:** la densidad y la forma son globales (`SurfaceRegistry`), no por pantalla, así que el portátil y el monitor externo no pueden tener densidades distintas. **Modular:** los segmentos se encienden y apagan, pero no se reordenan dentro de un grupo ni se añaden módulos. |
| Hub Next (2026-12-16) | Implementado: (1) `hub.density` y `hub.shape` por pantalla, con la variante general como reserva, en el Hub, sus popouts, los paneles y los widgets de escritorio; (2) el ritmo entre píldoras es `HubMetrics.pillGap`; (3) `HubIpc.qml` y `HubToasts.qml`, con `BottomHub.qml` de 1230 a 999 líneas y el mismo contrato IPC. Pruebas: `test-cortetsu-bar-variants-runtime.py` y `test-cortetsu-screen-prefs.py`, y en anidado `test-hub-per-screen.py`; `test-hub-anchors.py` y `test-hub-autohide-edge.py` pasan con dos densidades a la vez (`CORTETSU_TEST_HUB_MIXED=1`). Gate completo en verde y `realm qa` con 820 comprobaciones sin fallos sobre `134faad4`; QA en vivo por IPC sobre `fcd213e1` con eDP-1 y una salida headless: 60 px y Clásica frente a 46 px e islas, zonas 64 y 50, y un aviso sin cambio de zona. La interfaz en Ajustes es de Settings Next (4). No entran redimensionar ni reordenar dentro de un grupo, que no estaban en «Trabajo». Las filas «Falta», «Deuda» y «Trabajo» describen el estado anterior. |
| Deuda | `BottomHub.qml` tiene 1230 líneas: controlador, IPC, máscara de entrada y anfitrión de los toasts (`BottomHub.qml:18`, `:992-1013`). El invariante del hueco entre píldoras (2 + 2 × 3) sigue sin nombre (pendiente de la fase 2). 20 literales de geometría en `modules/bar`. |
| Trabajo | (1) Densidad y forma por pantalla: rutas `hub.density` y `hub.shape` en `ScreenPrefs.SCOPED` y en `SCREEN_PATHS` (`desktop-runtime-rs/src/theme_profile.rs:38`), leídas por `CortetsuConfig.forScreen` y con la elección global como reserva. (2) El invariante del hueco con nombre en `HubMetrics.js`. (3) Toasts e IPC fuera de `BottomHub.qml`, sin cambiar el comportamiento. |
| Pruebas y criterio | Hecho cuando `test-cortetsu-hub-islands-runtime.py`, `test-cortetsu-hub-shape-runtime.py`, `test-hub-anchors.py`, `test-hub-autohide-edge.py` y `test-cortetsu-screen-prefs.py` pasan con dos salidas anidadas con densidades distintas, y `realm qa` no da ningún hallazgo de `LayoutAudit`. El reparto de (3) no cambia ninguna captura ni el contrato IPC. |
| Riesgo | **HIGH**: es la superficie P0. La máscara de entrada y `exclusiveZone` afectan a cada monitor, y una regresión deja la sesión sin barra. |
| Archivos compartidos | `BottomHub.qml` (toasts, con Notificaciones), `CortetsuConfig.qml`, `ScreenPrefs.js` y `theme_profile.rs` (con Settings Next), `HubMetrics.reserve` (lo leen `drawers/Panels.qml` y los widgets de escritorio), `SurfaceRegistry.js`. |

### Ajustes → Settings Next

| | |
|---|---|
| Settings Next (2026-12-16) | Implementado: (1) `test-cortetsu-settings-runtime.py` de 161 s a 49 s, con los mismos 79 escenarios en paralelo; no había cuelgue y ya estaba en el gate y en CI; (2) al pulsar, el botón se cuadra y el pulgar del interruptor se estira, y la pestaña elegida se asienta (`tst_InteractionShapes.qml`); (3) 18 literales de espaciado de `modules/settings` pasados a tokens; (4) densidad y forma del Hub por pantalla en `ScreensSection.qml`; (5) fila de widgets de la matriz corregida. Las filas «Falta», «Deuda» y «Trabajo» describen el estado anterior. |
| Estado | **VERIFIED**. Settings 2.0 `DONE` con QA física en los tres temas. |
| Cubierto | Temas Ink, Washi y Kurogane, con su material y su geometría. Doce rutas por pantalla. Integraciones (`IntegrationsSection.qml`, `UpdatesIntegrations.qml`). Selector de variantes común (`controls/VariantPicker.qml`). Búsqueda, restablecimiento por control y perfiles. |
| Falta | **Material 3 Expressive:** las formas expresivas animadas en reposo de end-4 y Nebula se descartaron en 3.0 por ENERGY 1, MOTION 1 y ADR-008 (`REFERENCIAS_END4_CAELESTIA_NEBULA.md:68`). Lo que queda compatible es la expresividad en la interacción: la forma de los controles al pulsarlos, los estados y las transiciones entre páginas, nunca en reposo. **Perfil por monitor:** las variantes del registro no admiten excepción por pantalla (ver Hub Next). |
| Deuda | El módulo con más literales de geometría (64). `test-cortetsu-settings-runtime.py` agota sus 120 s también en `84f950c3`, sin diagnosticar y fuera del gate (nota de la sesión del Hub del 2026-12-14). `MATRIZ_COMPARATIVA.md` dice que Cortetsu no ajusta los widgets a una rejilla, y ya lo hace (`desktop/Editor.qml:78`, `:220`). |
| Trabajo | (1) Diagnosticar el agotamiento de `test-cortetsu-settings-runtime.py` y devolverla al gate. (2) Expresividad solo en la interacción, con los tokens de movimiento y respetando `reducedMotion`, en `components/` (botones, interruptores, pestañas). (3) Un tramo de geometría en `modules/settings`. (4) La interfaz de las excepciones por pantalla que añada Hub Next, en `ScreensSection.qml`. (5) Corregir la fila de widgets de la matriz comparativa. |
| Pruebas y criterio | `test-cortetsu-settings-runtime.py` termina en menos de 60 s tres veces seguidas y vuelve a una lista de CI. El reposo no cambia (`idle-baseline.py` dentro de los umbrales de F0 y ningún temporizador nuevo en reposo). El contraste lo valida el gate actual. |
| Riesgo | **NORMAL**. Lo de `components/` cambia el aspecto de todas las superficies. |
| Archivos compartidos | `components/` (todas), `settings/sections/*VariantPicker.qml` y `*Section.qml` (cada superficie toca la suya), `ScreensSection.qml`, `CortetsuConfig.qml`. |

### Notificaciones → Notifications 2.0

| | |
|---|---|
| Estado | **VERIFIED**. La variante Compactos está verificada; el cierre por la app y las acciones no residentes están `DONE`. |
| Notifications 2.0 (2026-12-15) | Implementado: (1) los emergentes de una misma app comparten una plaza con `+N`, que la abre hasta cinco tarjetas; el crítico y el aviso sin nombre de app nunca se agrupan, la caducidad es por aviso y la portada no cambia con el puntero o un botón enfocado encima; (2) avisos vivos e historial guardado agrupados por día y, dentro del día, por app; (3) `NOTIFICATIONS.md` reescrito. Pruebas en el gate: `tst_NotificationGroups.qml`, `test-cortetsu-notification-groups-runtime.py` y los pasos de grupo de `test-notification-input-region-runtime.py`; `realm qa` captura una ráfaga de cinco por densidad. Las filas «Falta», «Deuda» y «Trabajo» describen el estado anterior. |
| Cubierto | Agrupación por app de los avisos vivos en el centro, plegable y con recuento (`sidebar/Content.qml:57-98`). Historial persistido (`services/Notifs.qml`, `cortetsu-notifications`). Filtros, búsqueda, acciones, no molestar y modo privado. Densidad compacta. |
| Falta | El historial guardado no se agrupa: la lista es plana bajo los vivos (`sidebar/Content.qml:14-17`, `:39`). Los avisos emergentes tampoco se agrupan, así que una app que manda cinco avisos ocupa las cinco plazas de la pila. |
| Deuda | `docs/NOTIFICATIONS.md` describe un parche de Caelestia que ya no existe: «What this covers», «What is explicitly out of scope» y «Status». |
| Trabajo | (1) Agrupar los avisos emergentes de una misma app en una tarjeta con recuento, que se abra para ver el resto, en `notifications/Wrapper.qml` y `CortetsuNotificationModel.js`. Un aviso crítico nunca se agrupa. (2) Historial agrupado por app y por día en `sidebar/Content.qml`. (3) Reescribir esas secciones de `NOTIFICATIONS.md`. |
| Pruebas y criterio | Prueba QML nueva de la regla de agrupación (orden de llegada, crítico aparte, caducidad por aviso), más `test-cortetsu-notice-cards-runtime.py`, `test-notification-history-runtime.py`, `test-notification-input-region-runtime.py` y `test-cortetsu-notification-variants-runtime.py`. Hecho cuando cinco avisos de una app ocupan una plaza en las dos densidades y la máscara de entrada sigue la pila real. |
| Riesgo | **NORMAL**. La máscara de entrada y la caducidad compartida con el modelo ya dieron regresiones antes. |
| Archivos compartidos | `drawers/Panels.qml` (anfitrión de los avisos, `:185-195`, y del OSD), `NotificationsSection.qml`. |

### OSD → OSD 2.0

| | |
|---|---|
| Estado | **VERIFIED**. Tres variantes (`SurfaceRegistry.js:114`); la latencia es de un vsync. |
| Cubierto | Mini OSD flotante (losa vertical en el borde derecho) y compacto («Mínima»). Volumen, brillo, micrófono, perfil y multimedia con portada (`osd/MiniReading.qml`). Borde por pantalla (`osd.position`). |
| Falta | La rueda de brillo sigue pendiente de comprobar, porque depende del dispositivo. |
| Deuda | 17 literales de geometría en `modules/osd`. |
| Trabajo | Hecho en OSD 2.0 (2026-12-15): (1) por decisión de Dilan, la reserva es la losa flotante; una elección guardada se conserva aunque iguale la reserva. Quien había elegido la cápsula cuando era la reserva no tenía nada guardado y pasa a la losa; una generación anterior muestra la cápsula si no hay elección guardada. (2) Cuatro esquinas para la «Mínima» (`osd.position`, por pantalla), con la geometría en `osd/MiniPlacement.js`. Queda (3), el tramo de geometría. |
| Pruebas y criterio | `tst_MiniPlacement.qml`, `tst_SurfaceRegistry.qml`, `test-cortetsu-osd-variants-runtime.py` y `test-cortetsu-first-frame-contract.py`. `realm qa` recorre la reserva con el Hub en sus cuatro bordes y la «Mínima» en sus cuatro esquinas (`qa_osd_placement`, por `miniOsd placement`). |
| Riesgo | **NORMAL**. |
| Archivos compartidos | `drawers/Panels.qml` (con Notificaciones), `SurfaceRegistry.js`, `ScreenPrefs.js` y `theme_profile.rs` si cambian los valores de `osd.position`, `CortetsuPopupSurface` (lo usan las tres variantes). |

### Launcher → Launcher 2.0

| | |
|---|---|
| Estado | **VERIFIED**. Dos variantes; «Clásico» verificado el 2026-12-14. |
| Launcher 2.0 (2026-12-15) | Implementado: (1) nueve proveedores con activado y orden persistidos (`launcher/services/LauncherProviders.js`); (2) una acción secundaria por resultado con Mayús+Intro; (3) TR-04 fijado con prueba en archivos y en la calculadora, que estaba rota (`Qalculator` no existía) y pasa a `Calc.qml`. Prueba: `test-cortetsu-launcher-providers-runtime.py`. Las filas «Falta» y «Trabajo» describen el estado anterior. La biblioteca de juegos sigue pendiente. |
| Cubierto | Búsqueda aproximada por proveedor (`LauncherSection.qml:75-115`). Prefijo de acciones, calculadora, archivos sobre `plocate` (`ContentList.qml:137`), emojis, esquemas y fondos. Menú de aplicación (`LauncherAppDialog.qml`). Estados de ayuda, carga y error (TR-01) y descarte de respuestas obsoletas (TR-03), integrados en el lote 1. |
| Falta | **Proveedores opcionales:** cada proveedor solo tiene el interruptor de búsqueda aproximada; ninguno se puede apagar ni reordenar. **Acciones rápidas:** sobre un resultado solo existe el menú de aplicación, sin acción secundaria con el teclado (abrir carpeta, copiar ruta, nueva ventana). TR-04 sigue sin integrar. La biblioteca de juegos (GL-01 a GL-03) es candidata con owner `hardware-runtime-rs`. |
| Deuda | 18 literales de geometría. La matriz cita `modules/launcher` en 77 filas: 36 son candidatas con owner y 13 exigen autorizar una API externa (`apis-externas.md`). |
| Trabajo | (1) Registro de proveedores con activado y orden persistidos, sin duplicar los servicios de `launcher/services/`. (2) Una acción secundaria por tipo de resultado, con Mayús+Intro o el menú, en `AppList.qml` y `ContentList.qml`. (3) TR-04. La biblioteca de juegos se deja como incremento aparte. |
| Pruebas y criterio | `test-cortetsu-launcher-variants-runtime.py`, `test-cortetsu-launcher-apps-runtime.py`, `test-cortetsu-launcher-mode-actions-runtime.py`, `test-launcher-focus-runtime-contract.py` y una prueba de proveedor apagado (no aparece, no consulta y su prefijo no hace nada). Hecho cuando apagar un proveedor también apaga su sonda: ningún `Process` suyo arranca. |
| Riesgo | **NORMAL**. |
| Archivos compartidos | `LauncherSide.qml` usa `desktop/ServiceUse.qml` (con Widgets y Bloqueo), `LauncherSection.qml`. |

### Tray → Tray 2.0

| | |
|---|---|
| Estado | **VERIFIED**. Bandeja y submenús VERIFIED en el inventario de superficies; prueba con un AppIndicator real (`0b61673a`). |
| Cubierto | Menús multinivel con `StackView`, flechas, Escape y volver (`bar/popouts/CortetsuTrayMenu.qml:58`, `:146`, `:239-244`). Iconos SNI sin recolor. Una app que se cierra con su submenú abierto no rompe el menú. |
| Falta | **«Sin textura»:** el menú se dibuja sobre `CortetsuPopupSurface` (`CortetsuTrayMenu.qml:11`), que pone grano en todos los popouts (`CortetsuPopupSurface.qml:26`): 0,05 en Ink (`CortetsuDesignDefaults.js:58`), 0,08 en Washi y 0 en Kurogane (`ThemeProfiles.js:39`, `:90`). |
| Deuda | Ninguna más con evidencia. La legibilidad de iconos monocromos en Washi y Kurogane solo se vio en anidado, sin iconos SNI reales (Hub 2.0, criterio 7). |
| Trabajo | Tray 2.0 hecho (2026-12-15): `CortetsuPopupSurface` tiene la propiedad `grain`, con el token del tema por defecto, y `CortetsuTrayMenu` la pone a 0. Ningún otro popout cambia. La regresión está en `test-cortetsu-service-popouts-runtime.py` (gate): mide el grano que dibuja el material del menú y el de un popout sin ajustar, con los valores de Ink, Washi y Kurogane. |
| Pruebas y criterio | `tst_TrayNavigation.qml`, `tst_TrayStackOwnership.qml`, `test-cortetsu-tray-menu.py` y una comprobación de que el menú tiene grano 0 en los tres temas y los demás popouts conservan el suyo. Hecho cuando `realm qa` captura el menú sin grano en Ink y Washi. |
| Riesgo | **LOW**. |
| Archivos compartidos | `components/CortetsuPopupSurface.qml`, con 20 usuarios; el cambio solo añade una propiedad. |

### Bloqueo → Lockscreen 2.0

| | |
|---|---|
| Estado | **VERIFIED**. Escena y Clásico verificados el 2026-12-14, con PAM falso, la superficie real en anidado y la fuga de `ServiceUse` corregida. |
| Cubierto | Composición de Nebula como referencia, sin copiar (`a7d74b7b`). `WlSessionLock` (`lock/Lock.qml:18`). PAM con los estados Error, MaxTries y Failed, y factores opcionales de huella y cara (`lock/Pam.qml:12-38`). Bloq Mayús y Bloq Num. Primer fotograma en 83 ms. Clásico sin avisos a la vista ni sondas. |
| Falta | Nada del objetivo con evidencia de un defecto. La escena animada de varios segundos de Nebula quedó descartada (`REFERENCIAS_END4_CAELESTIA_NEBULA.md`, fila Bloqueo): el desbloqueo depende de PAM, no de una escena. |
| Deuda | 33 literales de geometría, el segundo módulo. Posiciones de 12 en `LockCard` que la métrica no cuenta (`x:`/`y:`). |
| Trabajo | Solo pulido visual: el tramo de geometría en `lock/` y una pasada de `LayoutAudit` en las dos variantes y a 1280×720. `Pam.qml`, `Lock.qml` y la liberación no se tocan. |
| Pruebas y criterio | `test-cortetsu-lock-variants-runtime.py`, `test-lock-surface-nested.py --variant classic --shots`, `test-cortetsu-lock-card-runtime.py`, `tst_ServiceUse.qml` y `bench-osd-lock-latency.py`. Hecho cuando el primer fotograma sigue por debajo de 100 ms y el diff no toca `Pam.qml` ni `Lock.qml`. |
| Riesgo | **HIGH** por la superficie, aunque el trabajo sea visual: un bloqueo roto deja la sesión sin entrada. Va con QA física (memoria: el arnés falso de PAM y faillock). |
| Hecho (2026-12-15) | Los 33 literales de geometría de `lock/` son ya `CortetsuDesign.spacing*` o múltiplos de `spacingUnit`, y las posiciones de 12 y 14 de `LockUsageCard`, `LockMissed` y la tarjeta de red también. `test-cortetsu-lock-variants-runtime.py`, que corre en el gate, falla si vuelve un literal de los que detecta `qml-geometry-debt.py` o un hallazgo de `LayoutAudit`: dos variantes a seis resoluciones (1280×720 a 3840×2160), con bloqueo por intentos, Bloq Mayús y doce puntos, dos monitores a la vez, `LockMissed` con avisos y `LockMusicCard` sin reproductor por separado, y todo otra vez a escala 1,5. `LayoutAudit` ya daba 0 hallazgos antes del cambio. Capturas anidadas de antes y después en las dos variantes. Sin cambios en `Pam.qml`, `Lock.qml` ni `LockSurface.qml`. Pendiente: QA física de Dilan. |
| Archivos compartidos | `lock/LockMusicCard.qml` y `LockUsageCard.qml` (con Widgets), `desktop/ServiceUse.qml`. |

### Widgets → Widget System 2.0

| | |
|---|---|
| Widget System 2.0 (2026-12-16) | Implementado: (1) `components/CortetsuMeter.qml` y `components/CortetsuMediaCard.qml` (con `CortetsuMediaTransport` y `CortetsuMediaPlayButton`), adoptados en los widgets y el dashboard; (2) `DesktopWidget.qml` de 730 a 147 líneas, con un archivo por tipo en `desktop/widgets/`. El render de los 17 tipos, los medidores del dashboard y su reproductor compacto y completo es idéntico byte a byte al anterior. Pruebas en el gate: `tst_CortetsuMeter.qml`, `tst_CortetsuMediaCard.qml` y la prueba de widgets, que dibuja todos los tipos. El bloqueo adoptó después `CortetsuMediaTransport` y el OSD la tarjeta entera, también con render idéntico byte a byte. Las filas «Falta», «Deuda» y «Trabajo» describen el estado anterior. |
| Estado | **POLISHED**. 17 tipos (`desktop/DesktopLayout.js:17`), editor por monitor con ajuste a bordes y rejilla y deshacer y rehacer (`desktop/Editor.qml:16`, `:78-80`, `:220`). `test-cortetsu-desktop-widgets-expansion-runtime.py` lo cubre, pero no hay QA física registrada del sistema completo. |
| Cubierto | Los servicios se comparten: los widgets reutilizan `Players`, las sondas de CPU y GPU y `ServiceUse` en lugar de abrir otras. |
| Falta | **Componentes reutilizables:** la presentación se repite. Hay cuatro dibujos de MPRIS: `DesktopWidget.qml:658`, `dashboard/DashMediaPlayer.qml`, `lock/LockMusicCard.qml` y `osd/FullContent.qml`. También hay dos dibujos de métricas: `metricView` de los widgets y `dashboard/DashGauge.qml`. **Modularidad:** los 17 tipos son 15 `Component` en línea dentro de `DesktopWidget.qml` (730 líneas), con un mapa fijo (`:87-92`). |
| Deuda | La del punto anterior. |
| Trabajo | (1) Sacar a `components/` una tarjeta de multimedia y un medidor, y adoptarlos en los widgets y el dashboard. El bloqueo y el OSD se adoptan después, cada uno en su sesión. (2) Partir `DesktopWidget.qml` en un archivo por tipo bajo `desktop/widgets/`, con el mismo mapa. |
| Pruebas y criterio | Pruebas QML nuevas de la tarjeta y del medidor, más `test-cortetsu-desktop-widgets-expansion-runtime.py` y `tst_ServiceUse.qml`. Hecho cuando las capturas de `realm qa` no cambian, el reposo no cambia y `qml-inventory.py --check` está al día (no lo comprueba `build-regressions`; nota de la verificación del launcher). |
| Riesgo | **NORMAL**. |
| Archivos compartidos | `dashboard/`, `lock/LockMusicCard.qml`, `osd/FullContent.qml` y `components/`. Por eso va después de Bloqueo y OSD. |

### Orden y paralelismo

Regla para todas las sesiones: cada una añade su entrada en `SurfaceRegistry.js` y edita solo su propia sección de Ajustes (`settings/sections/<Superficie>Section.qml` y su `*VariantPicker.qml`). Así el único choque esperable es una línea en el registro, que se resuelve al fusionar en serie. `docs/architecture/qml-inventory.md` se regenera (`qml-inventory.py`) después de cada fusión, no dentro de cada rama.

| Ola | Superficies | En paralelo | Motivo |
|---|---|---|---|
| A | Tray 2.0, Launcher 2.0, Lockscreen 2.0, OSD 2.0 | Sí, las cuatro | No comparten archivos, salvo `CortetsuPopupSurface.qml`: Tray solo le añade una propiedad y el OSD no lo edita. Launcher y Bloqueo solo leen `ServiceUse.qml`. OSD 2.0 espera antes la decisión de Dilan sobre la reserva. |
| B | Notifications 2.0, Hub Next | Sí, las dos | Notificaciones edita `drawers/Panels.qml`, así que va tras el OSD. Hub Next no toca `Panels.qml` ni los toasts por dentro: si saca los toasts de `BottomHub.qml`, los mueve sin cambiarlos. |
| C | Widget System 2.0 | No | Extrae componentes que adoptan el dashboard, el bloqueo y el OSD: necesita las olas A y B fusionadas. |
| D | Settings Next | No | Toca `components/` (todas las superficies), `ScreensSection.qml` y `CortetsuConfig.qml`, y la interfaz por pantalla depende de las rutas que añada Hub Next. |

Dentro de la ola A, el orden de fusión es Tray, Launcher, OSD y Bloqueo: del menor riesgo al mayor, y Bloqueo el último por la QA física. Toda la fase 4 sigue la decisión vigente: Thermos en línea y una sola sesión de implementación a la vez por archivo. Paralelo significa ramas o worktrees distintos sin archivos en común, no varias sesiones en el mismo checkout.
