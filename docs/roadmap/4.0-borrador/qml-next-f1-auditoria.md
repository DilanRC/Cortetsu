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
