# Orbital 2.0: estado frente al encargo (actualizado el 4 de diciembre de 2026, QA física)

Estado global: **DONE**: todos los requisitos están hechos, probados, instalados y verificados con puntero en la sesión real (eDP-1). GPU/VRAM se midieron en la iGPU con Orbital 2.1 ([RENDIMIENTO.md](RENDIMIENTO.md#orbital-21-gpu-vram-y-energía)). La suscripción dentro del cliente de Steam es una acción de la cuenta de Dilan y queda en el seguimiento de [CONTINUATION.md](../../CONTINUATION.md#seguimiento). Base existente reutilizada: catálogo Rust (`orbital.rs`), supervisor de reproducción (`orbital_session.rs`, Almamu `linux-wallpaperengine` en Wayland), biblioteca QML (`SteamLibrary.qml`, `SteamPlayback.qml`). Contratos: [ORBITAL_CONTRATO.md](../cortetsu-3.0/ORBITAL_CONTRATO.md), motores: [ORBITAL_MOTORES.md](../cortetsu-3.0/ORBITAL_MOTORES.md).

| Requisito | Estado | Dónde |
| --- | --- | --- |
| Biblioteca local unificada (estáticos + Workshop instalado + carpetas propias) | Hecho antes | `SteamLibrary.qml`, `orbital.rs` |
| Búsqueda, filtro por tipo y compatibilidad, carpetas | Hecho antes | `SteamLibrary.qml` |
| Ordenamiento: biblioteca, título, más recientes, tipo | **Nuevo** (`835d47fa`) | `sortMode`, persistido en `orbital-library-view.json` |
| Favoritos y colecciones | Hecho antes | supervisor `favorite`, `collection` |
| Historial de fondos animados (50, el último primero) | **Nuevo** | `orbital-history.json` (fuera de `orbital.json` para que el rollback siga leyéndolo), filtro «Recientes» |
| Inspector lateral con previsualización animada | Hecho antes | `inspectorOpen`, op `preview` |
| Configuración por monitor, perfiles, listas y rotación | Hecho antes | `apply`, `profile-*`, `playlist*` |
| Propiedades por fondo según el motor (bool/slider/combo) | Hecho antes | `--set-property` validado |
| Escalado, FPS 1–144, volumen y silencio | Hecho antes | `Selection` |
| Pausa con batería, fullscreen y contextos (Gaming) | Hecho antes | `pauseOnBattery`, `pauseFullscreen`, `Orbital.hold` |
| GPU integrada explícita en híbridos AMD/NVIDIA; `hwdec` | Hecho antes | vendor EGL Mesa; `hwdec no` con integrada |
| Reinicio automático del reproductor y liberación al cambiar | Hecho antes | `restarts`, ownership con acuses `covered`/`revealed` |
| Web | Bloqueado a propósito: CEF de Almamu corre con `no_sandbox` | se informa como no compatible |
| Catálogo online de Steam Workshop: búsqueda, páginas, orden (tendencia 1/7/30/365 días, valorados, suscritos, nuevos, actualizados), tipo, categoría, solo reproducibles, adulto | **Nuevo** (`05626626`, `a7899294`) | `orbital_workshop.rs`, `WorkshopBrowser.qml` (Orbital › Descubrir) |
| Suscripción y descarga | **Nuevo**, delegado en el cliente oficial de Steam | «Suscribirse en Steam» abre `steam://url/CommunityFilePage/<id>`; Orbital muestra los bytes que Steam escribió contra el tamaño publicado, detecta la instalación y reescanea la biblioteca. Cancelar = anular la suscripción en Steam (no se simula) |
| Caché persistente de metadatos y miniaturas del Workshop | **Nuevo** | `$XDG_CACHE_HOME/cortetsu/orbital-workshop`: páginas 30 min (copia caducada si no hay red), miniaturas con tope LRU de 256 MiB. La biblioteca local sigue con la caché de Qt |
| Rediseño visual inspirado en Wallpaper Engine | **Nuevo** (`86755903`) | Pestañas Instalados/Descubrir, tarjetas con favorito y marca de no reproducible o en pantalla, inspector con vista previa arriba y chips de tipo, origen y veredicto, filtros en bloque. Render en Ink, Washi y Kurogane con `render-orbital-library.py` |
| Cabecera y paneles comunes de SUPER+W (4.0) | **Nuevo** | Fila 1: «Fondos», pestañas, densidad de tarjeta (224/288), Actualizar, Vista compacta y Cerrar. Fila 2 en Instalados y Descubrir: búsqueda a la izquierda y recuento a la derecha («N fondos · N imágenes · N de Steam Workshop», o «N de M fondos» con filtros, más el estado de escaneo/error). Lateral de Instalados como la de Descubrir: Orden en chips, Tipo con recuentos sobre toda la biblioteca, Restablecer filtros solo con filtros activos, Colecciones y carpetas. Tarjetas con el tipo como icono con nombre accesible. Inspector de Instalados con selector de pantalla (solo con más de una) y estado de salida sobre «Aplicar»; el de Descubrir con filas «tipo · tamaño», «suscriptores · favoritos», «Actualizado <fecha>» y etiquetas en chips (las que son categoría filtran). Sin valoración: la API pública no da votos. Verificada en Hyprland anidado con `test-orbital-library-nested.py` (helper doble: ancho, estrecho, Ctrl+F, Escape por capas, Enter en la rejilla y Descubrir; en estrecho el primer Escape cierra el panel abierto porque la biblioteca reclama la tecla con `Keys.onShortcutOverride` frente al atajo del host) |
| Copia de Wallpaper Engine en SUPER+W (skin «modern») | **Nuevo** (2026-12-18) | Paleta medida del skin que Dilan usa (`uiskin: modern`, acento `#1976D2`, fondo «opal»), solo en `WeTheme.js`. **Calidad por monitor** (Configuración · <monitor>, con el diseño de WE): Baja/Media/Alta/Ultra, FPS, decodificación, partículas y paralaje (`--disable-particles`/`--disable-parallax`), pausas y restauración; se guarda por monitor en `orbital-quality.json` (no en `orbital.json`, que generaciones antiguas leen con `deny_unknown_fields`; `particles`/`parallax` solo se escriben en `Selection` cuando están apagados). Sin entrada, cada monitor parte de lo que tenía guardado; Aceptar reaplica solo ese monitor si reproduce. **Propiedades por fondo**: volumen, silencio y posicionamiento, más las del autor (`project.json`) en filas sin icono; las etiquetas `ui_browse_properties_*` se traducen como en WE; los colores del autor se ven pero no se aplican. **Elegir pantalla**: monitores dispuestos como en Hyprland con lo que muestra cada uno, «un fondo por pantalla» o «el mismo en todas», perfiles (cargar, guardar, exportar, importar), Cambiar el fondo y Quitar fondo; Dividir/Agrupar desactivados (Orbital no extiende un fondo entre pantallas). **Filtros del Workshop** con la semántica de WE: todo marcado salvo PG13 y R; desmarcar excluye la etiqueta (Steam hace AND con las requeridas) y, si en una sección queda una sola marcada, también se exige, porque excluir el resto deja pasar los fondos sin ninguna etiqueta de esa sección; «Mostrar solo» la exige; Tipo, edades, resolución y 25 géneros con Todo/Ninguno; tope del helper 64 etiquetas. Pruebas: `test-orbital-quality-runtime.py`, `test-orbital-workshop-runtime.py`, `render-orbital-library.py` (vistas 08–10) y `cargo test quality_switches` |
| Medición antes/después | Hecha para la vista de biblioteca y el proveedor; GPU/VRAM del renderer medidas en la sesión real con Orbital 2.1 | [RENDIMIENTO.md](RENDIMIENTO.md) |

## Workshop sin cuenta ni clave

Mecanismo (estudiado en WallpaperMachine, GPL-3, y haru, MPL-2; no se copió código): la página pública `steamcommunity.com/workshop/browse/?appid=431960` da los ids de una página (30, en el orden de Steam) y el total; `ISteamRemoteStorage/GetPublishedFileDetails/v1` da título, vista previa, etiquetas, tamaño y suscriptores sin clave. Límites: Steam corta en 1000 páginas por consulta; si cambia el HTML, Orbital lo dice (`layout-changed`) y no lo presenta como lista vacía. Ambos proyectos descargan con su propio inicio de sesión; Cortetsu no pide contraseñas ni tokens y deja la cuenta, la licencia y la descarga al cliente de Steam.

Compatibilidad antes de descargar, por la etiqueta de tipo: vídeo reproducible; escena probable (el supervisor inspecciona el proyecto instalado antes de aplicarlo); Web bloqueado (CEF sin sandbox); aplicación y preajuste no reproducibles.

Pruebas: `cargo test workshop` (8), `test-orbital-workshop-runtime.py` (Descubrir en el arnés con un helper falso: sin petición al abrir la biblioteca, filtros, suscripción, seguimiento en disco, reescaneo, sin conexión), `test-orbital-workshop-provider.py` (binario real contra un servidor local lento, caché, sin red y página ilegible).

## QA física (4-12, WS 9 vacío, puntero virtual, generación `20261204-071331-336563-251401774`)

Verificado en eDP-1:

- La biblioteca abre con miniaturas reales.
- La estrella aparece al pasar el puntero; el clic guarda el favorito en `orbital.json` y otro clic lo quita (`favorites: []` restaurado). Marcada se pinta en `colorWarning`.
- Descubrir funciona en vivo: 2 560 615 resultados, página 2 con «Siguiente», filtro Vídeos (1 108 820), miniaturas e inspector.
- «Suscribirse en Steam» lanzó `steam://url/CommunityFilePage/3847936812`, que se reenvió al cliente ya abierto («command line was forwarded»).

No se pulsó Suscribirse dentro de Steam: es una acción de la cuenta de Dilan. El seguimiento en disco y el reescaneo están cubiertos por `test-orbital-workshop-runtime.py`. Capturas en el scratchpad de la sesión; no se conservaron capturas con contenido personal.
