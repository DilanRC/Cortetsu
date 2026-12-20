# Cortetsu 4.0: plan, fases e integraciones

Catálogo de esta carpeta. Apunta a cada documento y no repite su contenido. El
estado vigente del proyecto está en [CONTINUATION.md](../../CONTINUATION.md).

## Estado por fase

Estado de F0 a F5 el 2026-12-20. F4 y F5 se cierran por decisión de Dilan; sus
reservas de QA están en el [seguimiento](../../CONTINUATION.md#seguimiento).

| Fase | Estado | Documento |
| --- | --- | --- |
| F0 Inventario | Cerrada | [F0-inventario.md](F0-inventario.md) |
| F1 Contratos (IPC v1 de solo lectura) | Cerrada | [F0-inventario.md](F0-inventario.md) |
| F2 Persistencia | Cerrada como motor y contrato con fixtures; ningún owner usa aún schema 2 | [F0-inventario.md](F0-inventario.md) |
| F3 Integración P0/P1 | 31 filas «Revisar» releídas y 6 incrementos hechos | [F3-triaje.md](F3-triaje.md) |
| F4 Escalado mixto, energía y experimentos | Cerrada por decisión de Dilan (I-5 «no concluyente») | [F4-triaje.md](F4-triaje.md) |
| F5 P2/P3 y adopción | Cerrada por decisión de Dilan (10 incrementos hechos) | [F5-triaje.md](F5-triaje.md) |
| Fase 7 Tecnología y rendimiento | Tres lotes hechos | [fase7-rendimiento.md](fase7-rendimiento.md) |

## Dónde está cada cosa

| Tema | Documento |
| --- | --- |
| Plan maestro (visión, objetivos, ADR-L1 de licencias) | [Cortetsu-4.0-plan-maestro-r1.md](Cortetsu-4.0-plan-maestro-r1.md) |
| Matriz de 1272 propuestas, con estado por fase | [Cortetsu-4.0-matriz-Noctalia-r1.csv](Cortetsu-4.0-matriz-Noctalia-r1.csv) |
| Auditoría QML Next, fase 1 | [qml-next-f1-auditoria.md](qml-next-f1-auditoria.md) |
| Integraciones autorizadas y su estado | [integraciones.md](integraciones.md), [registro](integraciones-registro.csv) |
| Filtro de APIs externas | [apis-externas.md](apis-externas.md) |
| Archivos cambiados entre snapshots | [archivos-cambiados-c24e4848..b9c60fc0.txt](archivos-cambiados-c24e4848..b9c60fc0.txt) |

## Generadores y comprobaciones

`scripts/verification/check-docs.py` ejecuta estos dos; no se editan a mano las
columnas que generan.

| Script | Qué hace |
| --- | --- |
| [estado-fases.py](estado-fases.py) | Regenera `estado_f0`, `estado_f3`, `estado_f4` y `veredicto_4_0` de la matriz (`--check` no escribe) |
| [integraciones-check.py](integraciones-check.py) | Comprueba los 75 IDs, los 30/45 y que ningún `INT-*` citado esté rechazado |

Apoyo de los generadores: [triage_reglas.py](triage_reglas.py),
[actualizar-matriz.py](actualizar-matriz.py).
