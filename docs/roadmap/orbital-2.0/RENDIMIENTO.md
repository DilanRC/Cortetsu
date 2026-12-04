# Orbital 2.0: rendimiento

Banco: `scripts/features/bench-orbital-library.py` (Quickshell offscreen aislado, doble de Orbital, catálogo real de `cortetsu-orbital catalog` o repetido hasta `--entries N`, mediana de 3 ejecuciones). Mide la vista de biblioteca, no el supervisor ni el renderizador.

## Línea base (`3d5fd18e`, 4-12)

| Entradas | Construcción | Primera miniatura | Búsqueda «a» | Scroll | RSS pico |
| --- | --- | --- | --- | --- | --- |
| 153 (real) | 35 ms | 92 ms | 12 ms | 63,8 fps | 186 MiB |
| 5000 | 31 ms | 237 ms | 68 ms | 63,0 fps | 268 MiB |

`cortetsu-orbital catalog` real: 22–27 ms, 153 entradas, 178 KB de JSON, ~14 MiB RSS.
