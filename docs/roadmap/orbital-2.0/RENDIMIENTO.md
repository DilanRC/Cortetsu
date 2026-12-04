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

No medido: GPU, VRAM y consumo en gaming o reposo del reproductor (no cambió en esta entrega).

## Tras el rediseño (`86755903`)

| Entradas | Construcción | Primera miniatura | Búsqueda «a» | Scroll | RSS pico |
| --- | --- | --- | --- | --- | --- |
| 153 (real) | 30 ms | 91 ms | 15 ms | 63,2 fps | 157 MiB |
| 5000 | 33 ms | 248 ms | 62 ms | 62,9 fps | 254 MiB |

Dentro de la variación entre ejecuciones de las tablas anteriores (búsqueda con 5000 entradas: 50–68 ms; primera miniatura: 187–248 ms).
