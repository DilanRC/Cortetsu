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
