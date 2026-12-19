# Cortetsu 4.0 · Plan maestro (revisión r1)

**Borrador de reconstrucción a partir del checkpoint 0043 y de la documentación de Cortetsu.** La versión del historial de la conversación queda pendiente de cotejo. Las fases, criterios y ejemplos describen trabajo propuesto. La auditoría de Noctalia aporta evidencia estática y deja pendientes las pruebas funcionales y físicas.

**Cambios de r1 sobre el borrador.** Añade visión, objetivos y no-objetivos; fija la licencia del repositorio (GPL-3.0-or-later, ADR-L1); explica la reclasificación de 25 decisiones; corrige el nombre de la columna `upstream_evidence`; fija los umbrales provisionales de F0 y actualiza la matriz del snapshot `c24e4848` al HEAD `b9c60fc0c63be580fec5f49e471498db58c40a22`. La matriz r1 conserva las 22 columnas originales y añade `cortetsu_head_vigente`, `cambio_desde_snapshot`, `motivo_reclasificacion` y `politica_licencia`. `actualizar-matriz.py` la regenera de forma determinista.

## Visión

Cortetsu 4.0 convierte el escritorio en un sistema que **explica y arbitra** su estado sin ceder el control. Cada recurso (pantallas, energía, GameMode, audio, notificaciones, almacenamiento) tiene un único dueño que valida, aplica y confirma. Un coordinador observa, simula y propone, y nunca escribe por su cuenta. La versión 3.0 consolidó superficies propias y generaciones reversibles. La 4.0 añade contratos estables de lectura, migraciones seguras de datos y políticas consentidas, medidas en hardware real.

## Objetivos

1. **IPC v1 de solo lectura** (`cortetsu.ipc`) con snapshot, catálogo y explicación, aislado por sesión y época y con estado ready/stale.
2. **Migración por formato** con backup verificado, staging, journal y readback para cada formato persistido, empezando por `SYSTEM.json` en el paso de schema 1 a 2.
3. **Integración incremental** de las 476 propuestas P0/P1 de la matriz, cada una con su prueba, su criterio y su reversión.
4. **Escalado mixto y políticas de energía** verificados físicamente en el HP Victus y en una segunda configuración.
5. **Presupuestos medibles** de latencia, CPU, PSS, wakeups y energía, que ningún incremento puede superar sin una decisión registrada.

## No-objetivos

- Mutaciones por el socket v1: aplicar, previsualizar, activar políticas y revertir siguen por las rutas de dominio existentes.
- Plugins ejecutables, shell arbitrario o argumentos libres en reglas.
- Un segundo escritor de cualquier recurso. El coordinador Go no sustituye a ningún owner.
- Portar Noctalia ni su arquitectura. La matriz es fuente de ideas, no de código, salvo lo que permita la política de licencias.
- Soporte de compositores distintos de Hyprland. Las propuestas de Niri o Sway solo valen como idea.
- Copiar código GPL-2.0-only o AGPL (ver ADR-L1).

## Política de licencias (ADR-L1, decidida el 2026-12-06)

**Decisión:** el repositorio se licencia como **GPL-3.0-or-later** (`LICENSE` en la raíz). `docs/PROVENANCE.md` sigue exigiendo registrar cada incorporación. La matriz contiene 62 filas GPL/AGPL de 19 plugins, 1.201 MIT, 6 CC0 y 3 MIT AND Apache-2.0.

| Licencia de origen | Regla | Filas |
|---|---|---:|
| MIT, CC0, MIT AND Apache-2.0, GPL-2.0-or-later, GPL-3.0-or-later | Copia permitida conservando avisos y registrándola en `docs/PROVENANCE.md`. | 1.238 |
| GPL-3.0-only, GPL-3.0 sin sufijo | Copia permitida. Los archivos derivados quedan GPL-3.0-only y llevan la cabecera SPDX correspondiente. | 25 |
| GPL-2.0-only | Incompatible con GPL-3.0: solo idea y comportamiento, sin copiar código ni assets. | 8 |
| AGPL-3.0 | Solo idea y comportamiento hasta una decisión propia. La única fila ya es DESCARTAR. | 1 |
| Ausente o ambigua | No usar hasta resolver la procedencia. | 0 |

Las 8 filas GPL-2.0-only (4 REIMPLEMENTAR, 3 ADAPTAR y 1 EXPERIMENTAR) se implementan sin copiar código. Las 4 filas GPL marcadas como ADOPTAR quedan desbloqueadas. La columna `politica_licencia` registra la regla fila a fila.

## Decisiones arquitectónicas

**IPC de solo lectura.** `cortetsu.ipc` v1 admite consultas de snapshot, catálogo y explicaciones, con separación por sesión, epoch y estado de frescura. Una caída del bridge deja el último snapshot marcado como obsoleto hasta consultar el nuevo epoch. Solicitudes de aplicar, previsualizar, activar políticas o revertir quedan fuera del socket v1. Los controles manuales usan rutas de dominio, owners y CLI/helpers existentes. El coordinador Go observa, simula, arbitra reglas y comprueba el consentimiento. Cuando una regla autorizada requiere actuar, delega una solicitud enumerada a la frontera tipada existente. El owner retiene validación, mutación, readback, reconciliación y rollback. El catálogo cerrado excluye shell arbitrario, plugins ejecutables, rutas a binarios proporcionadas por reglas y argumentos libres. Los controles manuales siguen disponibles si se detiene Go.

**Autoridad por recurso.** Display usa el runtime de hardware y el estado efectivo de Hyprland. Energía reutiliza las rutas de batería e inactividad con UPower y logind, y el owner existente para el perfil de energía. GameMode conserva su transacción y compare-and-restore. MPRIS, audio, notificaciones y almacenamiento extienden sus modelos actuales donde la evidencia lo respalde. Cada ampliación debe identificar el único escritor Cortetsu, el servicio que confirma el resultado y cómo se resuelve un cambio concurrente. Un mensaje de admisión o un toast no acredita una operación aplicada.

**Identidades independientes.** SemVer describe la versión de producto y compromisos de compatibilidad. `BUILD_ID` identifica el artefacto construido y permite localizar su manifiesto y procedencia. La versión de esquema pertenece a cada formato persistido. El major/minor de IPC identifica un cuarto contrato. Una versión de producto o un BUILD_ID desconocido no dispara conversiones ni indica por sí mismo incompatibilidad de datos.

**Migración por formato.** Cada owner registra las parejas compatibles de formato origen y destino, los discriminadores y las validaciones. Para un formato identificado y admitido, adquiere el lock del recurso, vuelve a leer el estado, crea y comprueba un backup con hash, prepara el destino en staging y valida esquema, semántica y posibilidad de reversión. La promoción y el registro deben sobrevivir a interrupciones. El readback comprueba que el owner consume el nuevo estado. Si falla la promoción o la validación posterior, se reconcilia el journal y se restaura el backup verificado. Ante un cambio externo irreconciliable o una restauración que no pueda comprobarse, se registra recuperación requerida y se bloquean nuevas escrituras del recurso. Un formato ambiguo, futuro o no admitido se conserva con diagnóstico. Para `SYSTEM.json`, el paso documentado de schema 1 a 2 conserva el manifiesto antiguo y registra su procedencia. La recuperación de una generación y la reversión de datos requieren sus propias comprobaciones.

## Fases de implementación

| Fase | Trabajo y responsables por dominio | Criterio de salida |
|---|---|---|
| F0 · Inventario | Plataforma y QA fijan snapshots, generaciones, owners, formatos, comandos vigentes y línea base de latencia, CPU, PSS, wakeups y energía. Vincular incidencias a IDs de la matriz. | Repetir línea base, confirmar unidad/entorno y acordar presupuestos medibles antes de comparar. |
| F1 · Contratos | Shell y coordinador delimitan IPC v1 y estados ready/stale. Plataforma y owners verifican rutas manuales, recibos y errores terminales. | Lecturas compatibles, dos sesiones aisladas, resnapshot tras reconexión y controles manuales con Go detenido. Rechazo de solicitudes mutadoras en v1. |
| F2 · Persistencia | Plataforma y owners revisan formatos admitidos, backups, validaciones, integridad y rollback mediante las rutas existentes. | Fixtures antiguas y nuevas, corrupción, versión futura, escrituras concurrentes, cortes en cada transición y restauración comprobada. |
| F3 · Integración P0/P1 | Requiere releer las 31 filas «Revisar» y aplicar ADR-L1. Owners seleccionan pequeños incrementos a partir de la matriz. Priorizar feedback de launcher, estado conocido/desconocido, protección del escritor y verificación de operaciones. | Cada incremento tiene ID fuente, prueba funcional, criterio de aceptación, resultado observado y ruta de reversión. Triaje de las 31 filas «Revisar» e incrementos propuestos: [F3-triaje.md](F3-triaje.md). |
| F4 · Escalado mixto, energía y experimentos | Display, energía y QA ejecutan pruebas con activación acotada. Las reglas avanzan por observación, simulación y activación consentida por dominio. | Matriz física y registros de medición. Si falla reversión, recuperación, UX o un presupuesto aprobado, se detiene la promoción. Triaje de las 156 filas e incrementos propuestos: [F4-triaje.md](F4-triaje.md). |
| F5 · P2/P3 y adopción | Owners eligen mejoras opcionales tras cerrar las dependencias. QA revisa accesibilidad, estabilidad, licencias y despliegue reversible. | Prueba por capacidad, evidencias archivadas, rollback ensayado y decisión de adopción trazada. |

## Clasificación de las 1.272 propuestas de Noctalia

La matriz conserva los 15 campos del checkpoint, incluidos ID normalizado, ID original, decisión, prioridad, evidencia upstream (`upstream_evidence`), SHA de Cortetsu, archivos afectados, licencia, riesgos y pruebas sugeridas. Añade fila de origen, enlace a Drive, clase 4.0, estado de evidencia, estado funcional, fase candidata y condición de avance. La clasificación aplica primero la decisión histórica de descartar o experimentar y luego la prioridad de las restantes. Así una propuesta descartada con P0 sigue registrada como descarte.

| Clase | P0 | P1 | P2 | P3 | Total |
|---|---:|---:|---:|---:|---:|
| P0/P1 con evidencia estática | 18 | 458 | 0 | 0 | 476 |
| P2/P3 de interés | 0 | 0 | 466 | 59 | 525 |
| Experimentos | 4 | 16 | 62 | 74 | 156 |
| Descartes | 14 | 73 | 17 | 11 | 115 |
| Total | 36 | 547 | 545 | 144 | 1.272 |

- **P0/P1 con evidencia estática.** `noctalia/translator::TR-01` propone distinguir carga, ayuda, error y resultado copiable en el launcher. Validar teclado y respuestas fuera de orden. `omerfuyar/screen-control::EXH0040-screen-control-02` documenta preview y rollback, que pasan al piloto de pantallas cuando el owner demuestre restauración.
- **P2/P3 de interés.** `noctalia/kaomoji::KAO-02` considera categorías sobre el proveedor existente sin duplicar el motor. Medir coste de carga y búsqueda antes de priorizar.
- **Experimentos.** `soulmanyes/workspace-restore::EXH0041-workspace-restore-04` conserva por separado la hipótesis de inicio y vigilancia automáticos. Probar aislado y medir actividad en reposo.
- **Descartes.** `omerfuyar/screen-control::EXH0040-screen-control-03` registra el descarte de lectura frecuente de workspaces con su justificación y evidencia.

Las referencias están fijadas por expediente. La matriz registra el snapshot de Cortetsu `c24e4848bd19f05036ba3ff525e558944ad4ef8c`. Cuando el informe arquitectónico cita reutilización observada en `843ea993ecfe8aa4991ed3765774c8b73d45daac`, conservar esa procedencia al confirmar owners y rutas. Comparar los resultados funcionales con la variante y build realmente ensayados. Etiquetar los beneficios como hipótesis hasta disponer de una verificación funcional correspondiente.

### Reclasificación respecto al checkpoint

25 filas tienen una `decision` distinta de `original_decision`:

- **20 `YA_EXISTE` → `ADAPTAR`.** Cortetsu ya tiene el servicio (por ejemplo `TIM-01` timer, `BATW-01` batería, `PP-01` GameMode, `KBD-01` teclado). Una clase 4.0 no puede quedar sin acción, así que pasan a `ADAPTAR` con el sentido de «adaptar solo si F0 demuestra una brecha». Si F0 no la encuentra, la fila se cierra sin código. De ellas, 10 son P1, 9 P2 y 1 P3.
- **5 `DESCARTAR PARA ESTE ESCRITORIO` → `DESCARTAR`.** Es solo una normalización de la etiqueta y el significado es el mismo.

La columna `motivo_reclasificacion` lo explica en cada fila.

### Actualización al HEAD vigente

Entre `c24e4848` y `b9c60fc0` hay 10 commits y 47 archivos cambiados (`archivos-cambiados-c24e4848..b9c60fc0.txt`): el portal FileChooser propio (`5be400de`…`8d822996`) y el conmutador Alt+Tab Tejido (`fa40bb40`). Con eso, 31 filas quedan como «Revisar» en `cambio_desde_snapshot`:

- **29 filas citan `cortetsu/modules/CortetsuHypr.qml`**, que Tejido modificó: `UMB-01..03`, `SPWS-01..03`, `HMIN-01..03`, `OVERVIEW-01/03`, `XWAY-01/02`, `KBD-01/02` y otras. Antes de F3 hay que volver a leer cada una contra el adaptador vigente, en especial `UMB-02` (época y resnapshot) y `HMIN-02` (no enfocar tras una acción fallida), que solapan con el comportamiento de Tejido.
- **2 filas proponen un selector de archivos por portal** (`EXH32-taildrop-01`, `EXH0041-reading-list-05`). El portal propio ya está activo, así que se reevalúan como posible `YA_EXISTE`.

El SHA original se conserva en `cortetsu_head` como procedencia, y `cortetsu_head_vigente` registra el SHA usado en esta revisión.

## Alcance reabierto y plan de medición

**Escalado mixto.** Probar el panel interno al 100 % con pantalla HDMI al 125 % y al 150 %, las salidas intercambiadas como primaria, cambios con ventanas abiertas y unplug durante preview. Cubrir posición y tamaño de overlays, nitidez bajo Wayland y XWayland, foco con teclado, puntero, captura y retorno de suspensión. El watchdog del owner debe restaurar la topología anterior o una disposición segura comprobada cuando falte una salida. Registrar clipping, fallos de foco, tiempo del primer frame, jitter y latencia de restauración.

**Políticas de energía.** Probar AC, batería, batería crítica, perfiles, suspensión/reanudación, tapa, HDMI y GPU híbrida. Consultar disponibilidad y estado efectivo al owner. Conservar control manual, precedencia, pausa, histéresis y cooldown. Usar simulación hasta corroborar transiciones, ausencia de bucles, comportamiento con GPU dedicada y lectura posterior a cada cambio. Umbrales de carga requieren detección de soporte y una prueba de reversión en hardware. Distinguir en UI y logs política recomendada, perfil solicitado, perfil efectivo y estado desconocido.

**Comparación.** En HP Victus y una segunda configuración representativa, fijar kernel, compositor, Qt, generación, driver, brillo, refresco, carga y nivel de batería. Repetir corridas pareadas y registrar dispersión junto a mediana y p95 cuando la muestra lo permita. Capturar consumo en reposo, wakeups, CPU, PSS, residencia de GPU y tiempos de transición. Definir en F0 umbrales y duración de prueba con la línea base. Un resultado en bus simulado no sustituye el cierre de una prueba física.

**Umbrales provisionales.** F0 debe confirmarlos o sustituirlos tomando como referencia `docs/PERFORMANCE.md` y `docs/PERFORMANCE_BASELINE_2026-09-04.md`. Hasta entonces, un incremento no se promueve si, frente a la línea base y con corridas pareadas (n ≥ 5, mediana y p95):

| Métrica | Regresión máxima |
|---|---|
| PSS del shell en reposo | +5 % o +8 MiB, lo que sea menor |
| CPU del shell en reposo (60 s) | +0,5 puntos |
| Wakeups/s en reposo | +10 % |
| Consumo en batería, pantalla fija | +3 % |
| Latencia p95 de apertura de superficies | +16 ms (un frame a 60 Hz) |
| Restauración de pantalla tras unplug/preview fallido | ≤ 15 s, sin quedar sin salida visible |

Si la dispersión entre corridas supera el umbral, el resultado es «no concluyente» y no se promueve. Los 12 s del wireframe de pantallas son un valor de muestra. El plazo real lo fija F4.

## Ejemplos de código

Los nombres del primer ejemplo ilustran la forma de los datos. Antes de implementar, tomar los nombres y campos efectivos del contrato instalado.

```json
{"protocol":"cortetsu.ipc","version":{"major":1,"minor":0},"op":"snapshot","session_id":"session-demo","session_epoch":3}
```

El siguiente pseudocódigo representa una migración dentro de un owner existente.

```text
migrar(recurso, bytes, destino):
    con lock del recurso:
        origen = identificar_y_validar(bytes)
        ruta = registro.buscar(origen.formato, destino)
        si ruta no está registrada: devolver diagnóstico sin escritura
        vigente = releer_estado_y_comparar(origen.revisión)
        respaldo = guardar_y_verificar_backup(vigente)
        preparado = ruta.convertir_en_staging(vigente)
        validar_esquema_semántica_y_plan_de_reversión(preparado)
        registrar_intención_durable(respaldo, preparado)
        intentar:
            promover_y_verificar_por_readback(preparado)
            registrar_confirmación_durable()
        ante fallo:
            reconciliar_journal_y_restaurar_si_es_seguro(respaldo)
            registrar_resultado_o_recuperación_requerida()
```

## Diagramas y wireframes

Los diagramas, wireframes y el manifiesto siguen en el ZIP original de Drive y no se copiaron a esta carpeta. Los enlaces relativos funcionan dentro del ZIP.

- Arquitectura de responsabilidades. Mermaid (`Cortetsu-4.0-diagrama-arquitectura.mmd`) · SVG (`Cortetsu-4.0-diagrama-arquitectura.svg`) · PNG (`Cortetsu-4.0-diagrama-arquitectura.png`)
- Migración, promoción y recuperación. Mermaid (`Cortetsu-4.0-diagrama-migracion.mmd`) · SVG (`Cortetsu-4.0-diagrama-migracion.svg`) · PNG (`Cortetsu-4.0-diagrama-migracion.png`)
- Pantallas, preview y cuenta atrás. SVG (`Cortetsu-4.0-wireframe-pantallas.svg`) · PNG (`Cortetsu-4.0-wireframe-pantallas.png`)
- Energía, estado efectivo y simulación. SVG (`Cortetsu-4.0-wireframe-energia.svg`) · PNG (`Cortetsu-4.0-wireframe-energia.png`)
- [Matriz CSV r1](Cortetsu-4.0-matriz-Noctalia-r1.csv) (original en el ZIP) · Manifiesto SHA-256 (`Cortetsu-4.0-SHA256SUMS.txt`)

Los wireframes interpretan los roles visuales sumi, tetsu, ai, shu y washi. Las muestras de color son conceptuales. La implementación debe consumir los tokens vigentes y validar contraste, lector de pantalla, tamaños, foco y movimiento reducido.

## Referencias

- Checkpoint 0043 y registro de integridad. [Roadmap Noctalia/Cortetsu](https://drive.google.com/file/d/1O5ppW6DBM5T1HATB0NTZnfxurauVcIeI/view) · [Matriz fuente](https://drive.google.com/file/d/18aUhHeQAgKI1lfLz6Ks_wQbPgXiaDimJ/view) · [Cobertura](https://drive.google.com/file/d/17J7XdhRVc0RCHbpETLB59TQ3qDc8iy4g/view) · [Verificación del checkpoint](https://drive.google.com/file/d/18vMYepyW_kx7y3iJRe5KK7vbqsNES0FS/view)
- Límites del runtime y alcance histórico. [Contrato nativo](https://github.com/DilanRC/Cortetsu/blob/main/docs/migration/NATIVE-RUNTIME.md) · [Roadmap del repositorio](https://github.com/DilanRC/Cortetsu/blob/main/docs/ROADMAP.md) · [Energía e inactividad](https://github.com/DilanRC/Cortetsu/blob/main/docs/POWER_AND_IDLE.md)
- Identidad. [Interfaz y sistema QML](https://docs.google.com/document/d/1aRr4GuYiarRQZZz9QslPcgIImM_ZsOGEKx2Qg2ObZ7E/edit) · [Cortetsu](https://github.com/DilanRC/Cortetsu/blob/main/README.md)
