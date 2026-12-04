# Orbital 2.0: estado frente al encargo (4 de diciembre de 2026)

Estado global: **PARTIAL**. Base existente reutilizada: catálogo Rust (`orbital.rs`), supervisor de reproducción (`orbital_session.rs`, Almamu `linux-wallpaperengine` en Wayland), biblioteca QML (`SteamLibrary.qml`, `SteamPlayback.qml`). Contratos: [ORBITAL_CONTRATO.md](../cortetsu-3.0/ORBITAL_CONTRATO.md), motores: [ORBITAL_MOTORES.md](../cortetsu-3.0/ORBITAL_MOTORES.md).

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
| **Catálogo online de Steam Workshop** | **Pendiente**: hoy solo abre la página del Workshop en Steam | ver abajo |
| **Descargas con progreso, cancelación y recuperación** | **Pendiente** | ver abajo |
| Caché propia de miniaturas | Pendiente: usa la caché de imágenes de Qt con `sourceSize` acotado | — |
| Rediseño visual integral | Pendiente | — |
| Medición antes/después (apertura, primera miniatura, scroll, VRAM) | Pendiente | — |

## Por qué el Workshop online no está hecho

- Buscar en el Workshop exige `IPublishedFileService/QueryFiles` de la Steam Web API, que requiere una clave de API personal. Guardarla y usarla es una decisión de Dilan (credencial y servicio externo).
- Descargar elementos de Wallpaper Engine (app 431960) exige una cuenta que posea el juego: `steamcmd` anónimo no sirve y no está instalado. La vía sin credenciales es que Steam descargue al suscribirse; Orbital podría seguir el progreso leyendo `steamapps/workshop/appworkshop_431960.acf` y `downloads/431960/`.

Decisión pendiente: clave de API en el llavero del sistema + suscripción vía cliente Steam (recomendado), o seguir solo con la biblioteca instalada.
