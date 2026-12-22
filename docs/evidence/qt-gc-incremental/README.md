# Qt 6.12.1 suelta propiedades de objetos QML vivos

Borrador de reporte para Quickshell, sin enviar. Medido el 2026-12-21 con Qt
6.12.1 y `quickshell-git 0.3.2.r11.g9b0f339`. El fallo ya tiene ficha en Qt
([QTBUG-152364](https://bugreports.qt.io/browse/QTBUG-152364)) y arreglo
en la rama 6.12 (`05e8f27e726c`, del 2026-12-03). La 6.12.1 no lo lleva. No hace
falta otra ficha en Qt; el texto en inglés es para el rastreador de Quickshell.

## Comprobaciones

| Prueba | Qt 6.12.1 | 6.12.1 con `05e8f27e726c` |
| --- | --- | --- |
| [main.cpp](main.cpp), 3 ejecuciones | la propiedad vale 0 en las 3 | vale 42 en las 3 |
| Rondas de `realm qa` con `af348f5c` y `QV4_GC_TIMELIMIT=5` | 2 de 6 con fallos (13 `RangeError` cada una) | 0 de 6 |
| Rondas con `d905b165` (popouts corregidos) y `QV4_GC_TIMELIMIT=5` | 0 de 25 | no medido |

Las dos librerías salen de las mismas fuentes y opciones; solo cambia el parche.
La reproducción demuestra el defecto de Qt sin Quickshell. En el shell, seis
rondas por rama apoyan que es el mismo, y los síntomas coinciden; no se ha
identificado qué objeto cambia de padre en mitad de la recolección.

## Report draft

**Title:** Qt 6.12.1 incremental GC frees QML properties of live objects; popups stop working

**Versions:** Quickshell 0.3.2.r11.g9b0f339, Qt 6.12.1, Arch Linux, Hyprland 0.57.2.

**Symptoms.** At random, a live window or item loses every property and
function declared in QML. The log shows one of these, usually with a garbage
line number:

```
Wrapper.qml[1125033536:-1]: RangeError: Maximum call stack size exceeded.
Cannot find member data
```

The object keeps painting and its C++ properties still work. Declared
properties read as `undefined`, `false` or `0`, so handlers take the wrong
branch. The `RangeError` is a consequence: a handler that relied on a lost
`bool` to stop kept writing the property it watched.

**Cause.** QTBUG-152364. The incremental collector visits weak values once. If
C++ then reparents an object, or changes its ownership, before the collection
ends, nothing marks its wrapper. The wrapper is destroyed and the storage of
the QML-declared properties goes with it, while the object stays alive.

**Reduced case.** `main.cpp` needs only QtQml and its private headers. It runs
one collection step by step and calls `setParent()` at the point where the 5 ms
budget may end a slice.

```
$ ./repro            # Qt 6.12.1
parent alive: true value: QVariant(int, 0)
$ ./repro            # 6.12.1 + 05e8f27e726c
parent alive: true value: QVariant(int, 42)
```

**Workaround.** `//@ pragma DefaultEnv QV4_GC_TIMELIMIT=0` in `shell.qml`
collects in one pass, so nothing can run in between.

**Suggestion.** Mention the workaround for Qt versions without that commit, or
set it by default while they are supported.
