# Orbital 2.0: rendimiento

Banco: `scripts/features/bench-orbital-library.py` (Quickshell offscreen aislado, doble de Orbital, catálogo real de `cortetsu-orbital catalog` o repetido hasta `--entries N`, mediana de 3 ejecuciones). Mide la vista de biblioteca, no el supervisor ni el renderizador.

## Línea base (`3d5fd18e`, 4-12)

| Entradas | Construcción | Primera miniatura | Búsqueda «a» | Scroll | RSS pico |
| --- | --- | --- | --- | --- | --- |
| 153 (real) | 35 ms | 92 ms | 12 ms | 63,8 fps | 186 MiB |
| 5000 | 31 ms | 237 ms | 68 ms | 63,0 fps | 268 MiB |

`cortetsu-orbital catalog` real: 22–27 ms, 153 entradas, 178 KB de JSON, ~14 MiB RSS.

## Después (`a7899294` + proveedor, 4-12)

| Entradas | Construcción | Primera miniatura | Búsqueda «a» | Scroll | RSS pico |
| --- | --- | --- | --- | --- | --- |
| 153 (real) | 31 ms | 90 ms | 10 ms | 63,7 fps | 179 MiB |
| 5000 | 30 ms | 197 ms | 51 ms | 62,9 fps | 274 MiB |

Sin regresión en la biblioteca local: Descubrir no se crea hasta pulsarlo. Probé precalcular las claves de búsqueda en minúsculas y no cambió los 50 ms con 5000 entradas, así que se descartó; el coste está en reconstruir el modelo de la rejilla.

Proveedor Workshop (red real, 4-12): primera página a los ~2,2 s y miniaturas hasta ~13 s (las vistas previas GIF no se redimensionan en el CDN de Steam: ~360 KB de media); la misma página desde caché, 4 ms. Con un Steam simulado de 1,5 s por respuesta la página llega a los 3,0 s, antes que las miniaturas. Arranque del shell tras instalar: ninguna conexión TCP de `qs` y ninguna caché del Workshop creada.

GPU y VRAM del reproductor: medidas con Orbital 2.1 (sección siguiente). Consumo en batería: en el seguimiento de [CONTINUATION.md](../../CONTINUATION.md#seguimiento).

## Tras el rediseño (`86755903`)

| Entradas | Construcción | Primera miniatura | Búsqueda «a» | Scroll | RSS pico |
| --- | --- | --- | --- | --- | --- |
| 153 (real) | 30 ms | 91 ms | 15 ms | 63,2 fps | 157 MiB |
| 5000 | 33 ms | 248 ms | 62 ms | 62,9 fps | 254 MiB |

Dentro de la variación entre ejecuciones de las tablas anteriores (búsqueda con 5000 entradas: 50–68 ms; primera miniatura: 187–248 ms).

## Orbital 2.1: GPU, VRAM y energía

Medición del renderizador (no de la biblioteca): `scripts/features/bench-orbital-renderer.py [--pid PID] [--seconds N]`. Sin root, solo lectura, JSON por proceso de `linux-wallpaperengine` con CPU % (`/proc/<pid>/stat`), RSS (`VmRSS`), y para amdgpu VRAM y GTT (`drm-memory-*` de `/proc/<pid>/fdinfo`, cada cliente DRM una vez) y ocupación del motor `drm-engine-gfx`. NVIDIA se consulta con `nvidia-smi`; si NVML falla (hoy: `Driver/library version mismatch` hasta reiniciar) se informa `available: false` con el motivo, nunca como 0.

Cambios:

- **Pausa con la sesión bloqueada.** `Orbital.qml` envía `locked` en el latido (fuente: `Lock.lockReady`, enlazado en `shell.qml`) y lo reenvía en cuanto cambia, sin esperar al intervalo. El supervisor pausa con motivo `locked`: mata el motor y deja la cubierta estática (libera VRAM), igual que `context`. Al desbloquear se reanuda en el siguiente ciclo. Orden de motivos: `monitor-off`, `locked`, `battery`, `context`, `resume`.
- **Audio único.** Si varios monitores reproducen con sonido (sin `muted` y volumen > 0), solo el primero por nombre de monitor conserva `--volume`; los demás arrancan con `--silent`. Se decide al arrancar cada motor: si el dueño se detiene después, los demás siguen en silencio hasta su próximo reinicio (el motor no cambia el volumen en vivo). La selección guardada no cambia.

Límite: `--hwdec` no se toca. El motor solo acepta `auto|nvdec-copy|no`; `auto` despierta NVDEC en la RTX 3050, por eso la política `integrated` fija `no` (decodificación por software, render en la iGPU). Una decodificación por hardware en la iGPU no está disponible hasta que el motor lo ofrezca (`ponytail:` en `orbital_session.rs`).

Sin medir todavía: la tabla de coste real de un fondo animado antes y después (no se instaló ni se reinició el shell en esta entrega).

## Orbital 2.2: un proceso para varias pantallas

Medido el 2026-12-05 en un Hyprland anidado de dos salidas (`WAYLAND-1` y una virtual `QA-1`, Mesa, `--hwdec no`, 30 fps, `--silent`), 12–15 s por muestra con `bench-orbital-renderer.py`. Revisión `843ea993` más el cambio de Orbital 2.2.

**Hechos previos al diseño** (motor lanzado a mano, sin supervisor):

- Un proceso con `--screen-root A --screen-root B` presenta en las dos salidas. `hyprctl layers` muestra una capa por monitor, nivel 0, namespace `linux-wallpaperengine` y **el mismo `pid`** en las dos. La detección por `pid` y monitor del supervisor sigue valiendo.
- Audio, medido con un PipeWire y un WirePlumber privados (runtime aislado, monitores ALSA/BlueZ/V4L2 desactivados: `pw-dump` sin nodos `alsa_`) y un sumidero nulo. Un proceso con una pantalla abre 2 flujos (`linux-wallpaperengine` y `mpv`, la banda sonora del vídeo). Un proceso con dos pantallas abre **3** (uno del motor y un `mpv` por pantalla) y dos procesos abren 4: el sonido del vídeo suena **una vez por pantalla**, igual que con dos procesos. `--volume` y `--silent` son del proceso entero. Por eso solo se agrupan selecciones sin sonido.
- Sin supervisor, mismo vídeo 1080p en las dos salidas:

| Caso | Procesos | RSS total | CPU total |
| --- | --- | --- | --- |
| 1 vídeo, 1 pantalla | 1 | 337 MiB | 16,7 % |
| 2 procesos × 1 pantalla (mismo vídeo) | 2 | 644,5 MiB | 36,3 % |
| 1 proceso × 2 pantallas (mismo vídeo) | 1 | 467,1 MiB (−27,5 %) | 35,0 % |
| 2 procesos × 1 pantalla (vídeos distintos) | 2 | 642,4 MiB | 31,1 % |
| 1 proceso × 2 pantallas (vídeos distintos) | 1 | 461,2 MiB (−28,2 %) | 31,9 % |

El ahorro es memoria (la segunda pantalla cuesta ~130 MiB en lugar de ~310 MiB); la CPU no baja, porque decodificar y dibujar cada pantalla cuesta lo mismo. Cumple el umbral (≥ 25 % menos RSS) con poco margen en vídeo; en escenas es mayor.

**Antes y después con el supervisor** (`cortetsu-orbital session`, misma selección en las dos salidas, `muted`, 30 fps, `gpu: integrated`; antes: binario de `843ea993`; después: este cambio):

| Fondo | Antes: procesos / RSS / CPU | Después: procesos / RSS / CPU | RSS |
| --- | --- | --- | --- |
| Vídeo 1080p «Seels» | 2 / 644,7 MiB / 38,2 % | 1 / 458,5 MiB / 38,0 % | −28,9 % |
| Vídeo 1080p «DIO» | 2 / 642,9 MiB / 48,9 % | 1 / 462,3 MiB / 48,5 % | −28,1 % |
| Escena «Watching the Universe» | 2 / 571,1 MiB / 1,1 % | 1 / 292,0 MiB / 1,1 % | −48,9 % |

Cómo repetirlo: `scripts/features/test-orbital-nested-playback.py` (sección *sharing*) comprueba el comportamiento; las cifras salen de lanzar el supervisor en el anidado con `scripts/integration/ws2_run.py --workspace N` y muestrear los `pid` de `snapshot` con `bench-orbital-renderer.py`.

**Coste que se acepta.** Un proceso no puede cambiar de pantallas. Cuando cambia el conjunto de miembros de un grupo (un monitor cambia de fondo, se pausa, se reanuda, se para, falla o se desconecta, o llega otro con la misma clave) los demás miembros pasan por la cubierta estática y un proceso nuevo (cubierta, proceso, revelado). No hay hueco, pero el monitor que no pidió nada ve un parpadeo al fondo estático y vuelve a animarse: despertar un monitor por DPMS, rotar la lista de reproducción de uno o cambiar el fondo de uno lo provoca en los demás de su grupo. Un monitor cuya cubierta tarda más de 3 s en confirmarse no retiene a los demás: arrancan sin él.

**No medido:** consumo con la GPU `system` (NVML sigue roto hasta reiniciar), vídeos de 4K, tres o más pantallas, y batería.
