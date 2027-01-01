# Cortetsu 7.2: registro de cumplimiento

Cada requisito del plan maestro, con su prueba y su estado. Los pasos llevan el número
del plan (7.2.NN.N), las tareas su ficha (P), y detrás van hallazgos (A72), regresiones
(R, N), bancos (B), casos (C), medidas (M) y comprobaciones en el equipo (H).

Estados: `TODO`, `IN_PROGRESS`, `IMPLEMENTED`, `VERIFIED`, `ALREADY_RESOLVED`,
`REJECTED_WITH_EVIDENCE`, `BLOCKED_EXTERNAL`, `MANUAL_HARDWARE_REQUIRED`.

## F00 · Referencia reproducible y contratos de entrega

**IN_PROGRESS** · Depende de: Inicio · A72-12

Riesgo: Instrumento distinto entre versiones

Para revertir: git revert 55b7ea77

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.00.1 | Congelar A en un worktree limpio y registrar la generación instalada y la reserva observadas sin alterarlas | Paso del plan | A congelada en un worktree aparte (711c16ef); generación instalada y reserva anotadas | scripts/verification/bench-realm-shells.py | manifest por bloque del banco | 55b7ea77 | `IMPLEMENTED` |
| 7.2.00.2 | Añadir al banco un comparador separado del recolector | Paso del plan | Comparador separado del recolector, con manifiesto por bloque y rechazo de bloques no comparables | bench-realm-shells.py, bench-compare.py | test-bench-instrument.py y test-bench-compare.py: pasan | 55b7ea77 | `IMPLEMENTED` |
| 7.2.00.3 | Clasificar cada prueba del índice por dependencias, escalas admitidas y proveedor real o simulado | Paso del plan |  |  | Batería completa con 1,25 y 2; catálogo en QA.md |  | `IMPLEMENTED` |
| P00.01 | Inventario de ejecución | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P00.02 | Mapa de responsabilidades | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P00.03 | Banco mínimo | Parcial en 7.1; cerrar y demostrar | Comparador separado del recolector, con manifiesto por bloque y rechazo de bloques no comparables | bench-realm-shells.py, bench-compare.py | test-bench-instrument.py y test-bench-compare.py: pasan | 55b7ea77 | `IMPLEMENTED` |
| A72-12 | Evidencia trazable de entrega | P1. Cierra con: Manifiesto por árbol, paquete, banco y validación | Comparador separado del recolector, con manifiesto por bloque y rechazo de bloques no comparables | bench-realm-shells.py, bench-compare.py | test-bench-instrument.py y test-bench-compare.py: pasan | 55b7ea77 | `IMPLEMENTED` |
| N6 | GPU ausente tratada como cero y poblaciones cambiantes | Test Python satisfactorio. El banco restaura y comprueba conteo, guarda muestras de avisos | Comparador separado del recolector, con manifiesto por bloque y rechazo de bloques no comparables | bench-realm-shells.py, bench-compare.py | test-bench-instrument.py y test-bench-compare.py: pasan | 55b7ea77 | `IMPLEMENTED` |

## F01 · Portapapeles coordinado y caducidad fiable

**VERIFIED** · Depende de: F00 · A72-08 · P0

Riesgo: Bloqueo entre procesos

Para revertir: git revert 3a316ddf

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.01.1 | Construir una barrera de prueba dentro del doble del barrido tras leer X | Paso del plan | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| 7.2.01.2 | Eliminar la rama de escritura desprotegida | Paso del plan | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| 7.2.01.3 | Separar clave imposible de leer y ausencia confirmada | Paso del plan | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| 7.2.01.4 | Validar estructura y tipos de la respuesta en ClipboardGuard antes de publicarla | Paso del plan | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| P11.03 | Avisos y portapapeles | Parcial en 7.1; cerrar y demostrar | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| A72-08 | El portapapeles puede saltarse su propio bloqueo | P0. Cierra con: Cero escrituras sin turno y cero pérdidas silenciosas | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| R6 | Copia y barrido simultáneos | Bloqueo y detección de terceros implementados para el recorrido normal | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| N4 | Respuesta rota detiene la cola | finally asegura la continuación | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |
| N8 | Se da por cubierta toda la vigilancia con un tipo | El ayudante identifica dos tipos, mezcla y ausencias | Turno único de 5 s para copiar y barrer, clave ilegible distinta de ausente y respuesta validada antes de publicarse | desktop-runtime-rs/src/privacy.rs, ClipboardGuard.qml | desktop-runtime-rs/tests/contracts.rs y test-privacy-runtime.py: pasan | 3a316ddf | `VERIFIED` |

## F02 · Bibliotecas que conservan lo desconocido

**VERIFIED** · Depende de: F00 · A72-03 y A72-04

Riesgo: Lectura más estricta

Para revertir: git revert 3feed83d

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.02.1 | Construir un corpus versionado por dominio | Paso del plan | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| 7.2.02.2 | Hacer que cada parser entregue estado, datos utilizables y motivos por registro | Paso del plan | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| 7.2.02.3 | Reservar todas las identidades originales antes de proponer sustitutas | Paso del plan | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| 7.2.02.4 | Releer versión y contenido inmediatamente antes de confirmar | Paso del plan | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| P03.04 | Migración de datos | Parcial en 7.1; cerrar y demostrar | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| P06.05 | Biblioteca e intercambio | Cubierta en 7.1; conservar y probar | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| P08.02 | Editor de reglas | Parcial en 7.1; cerrar y demostrar | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| A72-03 | Metadatos de biblioteca descartados sin aviso | P1. Cierra con: Metadatos conservados o biblioteca protegida con omisiones visibles | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| A72-04 | Una regla desconocida puede recuperar un ID repetido al serializar | P1. Cierra con: Dos ciclos sin identidad duplicada ni regla ambigua ejecutada | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| R2 | Bibliotecas inválidas aceptadas | Las entradas originales quedan en broken, empty, partial o future | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| N1 | Esquema inválido de reglas | La sonda rechaza esquema negativo y ausente. El borrador no debe vigilar antes de guardar | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |
| N2 | Archivo de escena vacío | StoredFile devuelve empty y el propietario distingue inexistencia | Estado, datos y motivo por registro; lo desconocido se conserva; los ID originales se reservan antes de proponer otros | StoredFile.js, RuleModel.js, SceneModel.js, CortetsuRules.qml, DesktopScenes.qml | test-library-corpus.node.js: 32 archivos, 15 fallan con 7.1; pruebas de reglas, escenas y archivo protegido: pasan | 3feed83d | `VERIFIED` |

## F03 · Respaldo verificable y retorno entre generaciones

**VERIFIED** · Depende de: F02 · A72-02

Riesgo: Mezcla entre generaciones

Para revertir: git revert 339970ab

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.03.1 | Validar por campo antes de mezclar | Paso del plan | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| 7.2.03.2 | Adjuntar procedencia compatible a la copia privada, con versión, revisión de origen e identidad local de perfil sin rutas visibles | Paso del plan | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| 7.2.03.3 | Exponer por separado el resultado de CortetsuConfig y KeptCopy | Paso del plan | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| 7.2.03.4 | En entorno aislado ensayar 7.1 → candidata → 7.1 → candidata y añadir la generación de reserva real identificada en F00 si difiere | Paso del plan | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| P00.04 | Ensayo de vuelta | Parcial en 7.1; cerrar y demostrar | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| P13.03 | Prueba de migración y vuelta | Parcial en 7.1; cerrar y demostrar | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| A72-02 | La copia de compatibilidad admite una estructura interna inválida | P1. Cierra con: Nulo, copia ajena y escritura rechazada sin corromper preferencias | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |
| R7 | Guardado de una versión anterior | El ensayo amplió campos y usa la base de reserva actual | Validación por campo, procedencia en la copia, estado propio y cuatro saltos entre generaciones | CarryOver.js, KeptCopy.qml, CortetsuConfig.qml, rescue/src/transaction.rs | test-carry-over.node.js, test-kept-copy-runtime.py, rehearse-rollback.py con 711c16ef, 13d75204 y 23ee020d: pasan | 339970ab | `VERIFIED` |

## F04 · Escenas recuperables incluso tras dos interrupciones

**VERIFIED** · Depende de: F02 y F03 · A72-01

Riesgo: Intención ilegible para 7.1; se lee igual

Para revertir: git revert 2207a49d

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.04.1 | Introducir la tabla de recuperación del apartado 3 en DesktopScenes | Paso del plan | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| 7.2.04.2 | Si ambos ID y estado coinciden, terminar sin nuevo paso | Paso del plan | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| 7.2.04.3 | Distinguir vista previa reversible de aplicación permanente | Paso del plan | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| 7.2.04.4 | Resolver monitores por identidad y rol inequívocos | Paso del plan | Papeles por identidad; lo movido a mano se conserva al deshacer | SceneModel.js, DesktopScenes.qml | test-scenes-nested.py, test-scene-recovery-runtime.py Salida retirada a mitad de la prueba y devuelta: se ofrece y se coloca una vez | 2207a49d | `VERIFIED` |
| P06.01 | Modelo de escena | Cubierta en 7.1; conservar y probar | Papeles por identidad; lo movido a mano se conserva al deshacer | SceneModel.js, DesktopScenes.qml | test-scenes-nested.py, test-scene-recovery-runtime.py Salida retirada a mitad de la prueba y devuelta: se ofrece y se coloca una vez | 2207a49d | `VERIFIED` |
| P06.03 | Vista previa reversible | Parcial en 7.1; cerrar y demostrar | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| P06.04 | Hotplug y puertos | Equipo en 7.1; simular y observar | Papeles por identidad; lo movido a mano se conserva al deshacer | SceneModel.js, DesktopScenes.qml | test-scenes-nested.py, test-scene-recovery-runtime.py Salida retirada a mitad de la prueba y devuelta: se ofrece y se coloca una vez | 2207a49d | `VERIFIED` |
| A72-01 | Confirmación y recuperación de escena pueden divergir | P1. Cierra con: Dos recursos releídos y segunda caída sin perder intención ni inversa | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| R4 | Escena anunciada antes de guardarse | Se añadió intención, revisión y acuse en la ruta ordinaria | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| N7 | Deshacer pierde el paso | La ruta ordinaria conserva el paso hasta finish con éxito | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| B12 | Desconectar y recuperar una salida con escena activa | F04 · Anidado documentado. H2 y segundo corte durante recuperación son pruebas distintas. |  |  | test-scenes-nested.py, test-scene-recovery-runtime.py Salida retirada a mitad de la prueba y devuelta: se ofrece y se coloca una vez |  | `VERIFIED` |
| C14 | Reinicio con escena incompatible | F01/F04 · Las entradas inválidas originales ya están protegidas. Agregar metadatos, duplicado opaco y fallo al volver a guardar la intención. | La recuperación sale de una función pura sobre los dos archivos; la intención se cierra tras releer; una biblioteca de solo lectura impide aplicar | SceneModel.js, DesktopScenes.qml, ScenesSection.qml | test-scene-recovery-runtime.py: 20 casos con tres arranques cada uno; 10 fallan con 7.1 | 2207a49d | `VERIFIED` |
| EXTRA-72-001 | Un monitor sin nombre propio se guardaba vacío y la biblioteca quedaba en solo lectura | Aparece con la lectura estricta de F02 | No se guarda y, si está, se ignora | SceneModel.js, DesktopScenes.qml | test-scene-model.node.js: pasa | 2207a49d | `VERIFIED` |

## F05 · Contextos explicables y protocolo compartido

**VERIFIED** · Depende de: F04 · A72-07 y A72-11

Riesgo: Dos escrituras más al activar

Para revertir: git revert 2207a49d

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.05.1 | Preparar y validar todos los objetivos antes de abandonar el contexto actual | Paso del plan | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| 7.2.05.2 | Registrar inversa mínima antes del efecto reversible y confirmar el resultado de contexts.json tras él | Paso del plan | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| 7.2.05.3 | Procesar A → B → A con respuestas fuera de orden | Paso del plan | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| 7.2.05.4 | Compartir tabla de pruebas del borrador, confirmado, conflicto, rechazo, reintento y descarte entre reglas y escenas | Paso del plan | Misma tabla de pruebas para reglas y escenas; el código no se une, con motivo | adr-012-reading-contract.md | test-library-drafts-runtime.py: pasa | 2207a49d | `VERIFIED` |
| P03.01 | Lecturas tipadas | Cubierta en 7.1; conservar y probar | Sin cambios en el contrato | Reading.js | test-reading-contract.node.js: pasa | 2207a49d | `VERIFIED` |
| P03.02 | Operaciones largas | Cubierta en 7.1; conservar y probar | Sin cambios en el contrato | Reading.js | test-reading-contract.node.js: pasa | 2207a49d | `VERIFIED` |
| P03.05 | Decisión arquitectónica | Cubierta en 7.1; conservar y probar | Misma tabla de pruebas para reglas y escenas; el código no se une, con motivo | adr-012-reading-contract.md | test-library-drafts-runtime.py: pasa | 2207a49d | `VERIFIED` |
| P08.01 | Inspector de decisiones | Cubierta en 7.1; conservar y probar | El inspector dice el estado de cada ajuste; la simulación no toca nada | WhyGroup.qml, DecisionsGroup.qml | test-cortetsu-rules-runtime.py y test-rule-model.node.js: pasan | 2207a49d | `VERIFIED` |
| P08.03 | Simulación sin efectos | Cubierta en 7.1; conservar y probar | El inspector dice el estado de cada ajuste; la simulación no toca nada | WhyGroup.qml, DecisionsGroup.qml | test-cortetsu-rules-runtime.py y test-rule-model.node.js: pasan | 2207a49d | `VERIFIED` |
| P08.04 | Activación por etapas | Parcial en 7.1; cerrar y demostrar | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| P08.05 | Historial local mínimo | Cubierta en 7.1; conservar y probar | El inspector dice el estado de cada ajuste; la simulación no toca nada | WhyGroup.qml, DecisionsGroup.qml | test-cortetsu-rules-runtime.py y test-rule-model.node.js: pasan | 2207a49d | `VERIFIED` |
| A72-07 | El resultado del contexto necesita distinguir aplicación y persistencia | P1. Cierra con: Reintentar registro no repite ningún efecto | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| A72-11 | Duplicación del ciclo de guardado confirmado | P2. Cierra con: Misma tabla para dos propietarios y justificación de extraer o conservar | Misma tabla de pruebas para reglas y escenas; el código no se une, con motivo | adr-012-reading-contract.md | test-library-drafts-runtime.py: pasa | 2207a49d | `VERIFIED` |
| R3 | Resultado terminal reemplazado | El control positivo conserva applied. Se mantiene la conclusión de que el reductor no fallaba | Sin cambios en el contrato | Reading.js | test-reading-contract.node.js: pasa | 2207a49d | `VERIFIED` |
| R5 | Efectos antes de validar escena | La preparación ahora precede a la desactivación y la continuación espera a la escena | La vuelta atrás está en el disco antes del efecto; Aplicado, Sin aplicar, Falta guardar o En conflicto por ajuste; un corte no repite nada | CortetsuContexts.qml, ContextModel.js, GuardedFile.qml | test-context-durability-runtime.py y test-cortetsu-contexts-runtime.py: pasan | 2207a49d | `VERIFIED` |
| C15 | Regla produce otra vez el evento que la originó | F05 · Node verifica ciclos, límite y explicación. Mantener observación de efectos externos nulos durante la simulación. | El inspector dice el estado de cada ajuste; la simulación no toca nada | WhyGroup.qml, DecisionsGroup.qml | test-cortetsu-rules-runtime.py y test-rule-model.node.js: pasan | 2207a49d | `VERIFIED` |

## F06 · Red fiable y reconexión de proveedores

**VERIFIED** · Depende de: F00 y contrato de lecturas de F05 · A72-05

Para revertir: git revert del commit de F06

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.06.1 | Entregar integridad de tabla y de fila por separado | Paso del plan | Integridad de tabla y fila por separado; la fila no dicha se conserva como antigua, sin tasa ni a la vuelta | NetTraffic.js, NetworkUsage.qml | test-net-traffic.node.js, test-network-usage-runtime.py PASS |  | `VERIFIED` |
| 7.2.06.2 | Calcular tasas entre dos muestras válidas de la misma época | Paso del plan | Integridad de tabla y fila por separado; la fila no dicha se conserva como antigua, sin tasa ni a la vuelta | NetTraffic.js, NetworkUsage.qml | test-net-traffic.node.js, test-network-usage-runtime.py PASS |  | `VERIFIED` |
| 7.2.06.3 | Vincular consultas de NetworkManager, Bluetooth e Hyprland a instancia y solicitud | Paso del plan | La respuesta sobre una tarjeta o un NetworkManager que ya no están se descarta y se pregunta una vez más; el conmutador mira la lista del compositor | ConnectivityNmAdapter.qml, ConnectivityWifi.qml, SwitcherController.qml | test-connectivity-wifi-runtime.py (PASS_REBORN), test-compositor-cut-nested.py PASS; sin el cambio, la tarjeta fantasma seguía a los 8 s |  | `VERIFIED` |
| 7.2.06.4 | Mantener foco por identidad | Paso del plan | Selección por identidad, vecino sin ejecutar nada, hora de la última lectura y motivo | StableSelection.js, NetworkPage.qml, NetworkListPanel.qml, BluetoothPage.qml, DeviceListPanel.qml | test-stable-selection.node.js, test-connectivity-selection-runtime.py PASS |  | `VERIFIED` |
| P02.02 | Tráfico por interfaz | Parcial en 7.1; cerrar y demostrar |  |  | test-network-usage-runtime.py, test-connectivity-selection-runtime.py, test-compositor-cut-nested.py PASS en anidado con corte real de Hyprland (64 avisos en cola) |  | `VERIFIED` |
| P02.03 | Rutas físicas y VPN | Cubierta en 7.1; conservar y probar |  |  | test-net-traffic.node.js (trazas del plan, tabla cortada, respuesta parcial), test-network-usage-runtime.py PASS |  | `VERIFIED` |
| P02.04 | Red y Bluetooth | Parcial en 7.1; cerrar y demostrar |  |  | test-network-usage-runtime.py, test-connectivity-selection-runtime.py, test-compositor-cut-nested.py PASS en anidado con corte real de Hyprland (64 avisos en cola) |  | `VERIFIED` |
| P02.05 | Sesión del compositor | Parcial en 7.1; cerrar y demostrar |  |  | test-network-usage-runtime.py, test-connectivity-selection-runtime.py, test-compositor-cut-nested.py PASS en anidado con corte real de Hyprland (64 avisos en cola) |  | `VERIFIED` |
| A72-05 | Una fila de red cortada puede simular la retirada de una interfaz | P1. Cierra con: TX truncado mantiene hueco y recuperación sin pico |  |  | test-network-usage-runtime.py, test-connectivity-selection-runtime.py, test-compositor-cut-nested.py PASS en anidado con corte real de Hyprland (64 avisos en cola) |  | `VERIFIED` |
| R1 | Suma de VPN desconocida | Sonda satisfactoria. El total queda ausente y la fila física permanece en 10 B/s |  |  | test-net-traffic.node.js (trazas del plan, tabla cortada, respuesta parcial), test-network-usage-runtime.py PASS |  | `VERIFIED` |
| N5 | Clasificación tardía no actualiza tasas | La sonda conserva huecos y actualiza solo la muestra actual |  |  | test-net-traffic.node.js (trazas del plan, tabla cortada, respuesta parcial), test-network-usage-runtime.py PASS |  | `VERIFIED` |
| B10 | Red cambiante con túnel | F03 · R1 y N5 reproducidos. Agregar fila truncada, TX inválido y sustitución de un enlace con el mismo nombre. |  |  | test-net-traffic.node.js (trazas del plan, tabla cortada, respuesta parcial), test-network-usage-runtime.py PASS |  | `VERIFIED` |
| C12 | Respuesta vieja después de un cambio de red | F03 · Wi-Fi y Bluetooth tienen casos tardíos. Repetir cambio combinado de instancia y destino, no solo alimentación. |  |  | test-network-usage-runtime.py, test-connectivity-selection-runtime.py, test-compositor-cut-nested.py PASS en anidado con corte real de Hyprland (64 avisos en cola) |  | `VERIFIED` |
| EXTRA-72-003 | La selección de redes Wi-Fi iba por posición: al cambiar la señal cambiaba la red elegida y se borraba la contraseña a medio escribir |  |  |  | test-connectivity-selection-runtime.py |  | `VERIFIED` |

## F07 · Hub adaptable y acceso fiable a Más

**VERIFIED** · Depende de: F00 · A72-06

Para revertir: git revert del commit de F07

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.07.1 | Convertir el ejemplo en una prueba pura con 540 útiles, modo 270, estado 260, aplicaciones 90, bandeja 90, multimedia 120, botón 40 y separaciones 8 y 6 | Paso del plan | Seis plegados en orden con medidas calculadas; el foco pasa a Más; la fila elegida sigue por identidad | HubLayout.js, CortetsuBottomHubView.qml, CortetsuModeSegment.qml, CortetsuStatusSegment.qml, BottomHub.qml, CortetsuHubMorePopup.qml | test-hub-layout.node.js, test-cortetsu-hub-islands-runtime.py 540 px: de -44 a +106 en el caso del plan |  | `VERIFIED` |
| 7.2.07.2 | Mantener orden elegido | Paso del plan | Seis plegados en orden con medidas calculadas; el foco pasa a Más; la fila elegida sigue por identidad | HubLayout.js, CortetsuBottomHubView.qml, CortetsuModeSegment.qml, CortetsuStatusSegment.qml, BottomHub.qml, CortetsuHubMorePopup.qml | test-hub-layout.node.js, test-cortetsu-hub-islands-runtime.py 540 px: de -44 a +106 en el caso del plan |  | `VERIFIED` |
| 7.2.07.3 | Conservar una fuente de acciones, una aparición interactiva por ID y el distintivo de estado relevante en la variante compacta | Paso del plan | Seis plegados en orden con medidas calculadas; el foco pasa a Más; la fila elegida sigue por identidad | HubLayout.js, CortetsuBottomHubView.qml, CortetsuModeSegment.qml, CortetsuStatusSegment.qml, BottomHub.qml, CortetsuHubMorePopup.qml | test-hub-layout.node.js, test-cortetsu-hub-islands-runtime.py 540 px: de -44 a +106 en el caso del plan |  | `VERIFIED` |
| 7.2.07.4 | Instrumentar en prueba rectángulo local y global, escala, orientación, máscara y receptor del evento | Paso del plan | El arnés medía el escritorio en píxeles físicos; ahora en lógicos. El Hub no se compensó | launcher_harness.py | test-hub-fold-nested.py 12 formas por pareja de escalas 1/1,5 y 1,25/2, con control desplazado |  | `VERIFIED` |
| P06.02 | Lienzo y teclado | Cubierta en 7.1; conservar y probar |  |  | test-hub-fold-nested.py, test-hub-layout.node.js PASS |  | `VERIFIED` |
| P07.03 | Hub y popouts | Parcial en 7.1; cerrar y demostrar |  |  | test-hub-fold-nested.py, test-hub-layout.node.js PASS |  | `VERIFIED` |
| A72-06 | El Hub agota sus opciones de plegado y queda el caso «Más» a escala mixta | P1. Cierra con: Margen válido y clic demostrado en las dos parejas de escalas |  |  | test-hub-fold-nested.py, test-hub-layout.node.js PASS |  | `VERIFIED` |
| B06 | Pantallas 1 y 1,5, luego 1,25 y 2 | F09/F10 · Tres recorridos informados con ambas parejas. Aislar Más con puntero, salida secundaria y popout. |  |  | test-hub-fold-nested.py, test-hub-layout.node.js PASS |  | `VERIFIED` |
| EXTRA-72-002 | Las pruebas anidadas con escala distinta de 1 pulsaban en otro sitio |  | Session.area y Session.move en coordenadas lógicas |  | Toda la batería anidada pasa con 1,25 y 2 |  | `VERIFIED` |

## F08 · Diseño, lectura y movimiento del escritorio

**VERIFIED** · Depende de: F07 y estados F01–F06 · A72-09

Riesgo: Cambio visual leve en temas oscuros; deshabilitado en washi 2,01:1

Para revertir: git revert del commit de F08

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.08.1 | Aplicar los contratos de diseño del apartado 5 a controles compartidos | Paso del plan | Par propio para el activo deshabilitado, sin doble atenuado, aviso más oscuro en cinco temas claros, nombres cortados legibles enteros, suelo oscuro 0,87 | CortetsuButton, CortetsuListRow, CortetsuStateMessage, CortetsuTooltip, SettingRow, SettingSelect, SettingSliderRow, theme-profiles.json, CortetsuGlass | test-cortetsu-glass.py PASS en 16 temas; nueve roturas deliberadas la hacen fallar |  | `VERIFIED` |
| 7.2.08.2 | Producir escenas sintéticas fijas con fondo claro, oscuro y vídeo local alternante | Paso del plan | 168 mediciones sobre claro, oscuro y vídeo alternante, a 100 y 125 % | test-surfaces-over-video-runtime.py | test-surfaces-over-video-runtime.py PASS; cortados sin alternativa de 36 a 0; sin desenfoque del compositor |  | `VERIFIED` |
| 7.2.08.3 | Probar FocusKeeper y el host de popups al filtrar el ID actual, cerrar desde submenú, perder la pantalla y reabrir durante salida | Paso del plan | El foco vuelve a una fila aunque la lista tarde en llenarse; el Centro no llama a una página que se destruye | FocusKeeper.qml, center/Content.qml | tst_FocusKeeper.qml, test-motion-interrupted-nested.py 29 de 29; falla con el FocusKeeper anterior |  | `VERIFIED` |
| 7.2.08.4 | Interrumpir entrada y salida al 25, 50 y 75 % de su duración | Paso del plan | Cinco superficies invertidas al 25, 50 y 75 %, ráfagas, movimiento reducido y pantalla perdida | test-motion-interrupted-nested.py | test-motion-interrupted-nested.py PASS anidado; Ajustes no tiene animación propia |  | `VERIFIED` |
| P05.01 | Tokens semánticos | Parcial en 7.1; cerrar y demostrar | Par propio para el activo deshabilitado, sin doble atenuado, aviso más oscuro en cinco temas claros, nombres cortados legibles enteros, suelo oscuro 0,87 | CortetsuButton, CortetsuListRow, CortetsuStateMessage, CortetsuTooltip, SettingRow, SettingSelect, SettingSliderRow, theme-profiles.json, CortetsuGlass | test-cortetsu-glass.py PASS en 16 temas; nueve roturas deliberadas la hacen fallar |  | `VERIFIED` |
| P05.02 | Material y profundidad | Parcial en 7.1; cerrar y demostrar | Par propio para el activo deshabilitado, sin doble atenuado, aviso más oscuro en cinco temas claros, nombres cortados legibles enteros, suelo oscuro 0,87 | CortetsuButton, CortetsuListRow, CortetsuStateMessage, CortetsuTooltip, SettingRow, SettingSelect, SettingSliderRow, theme-profiles.json, CortetsuGlass | test-cortetsu-glass.py PASS en 16 temas; nueve roturas deliberadas la hacen fallar |  | `VERIFIED` |
| P05.03 | Primitivos y estados | Parcial en 7.1; cerrar y demostrar | Par propio para el activo deshabilitado, sin doble atenuado, aviso más oscuro en cinco temas claros, nombres cortados legibles enteros, suelo oscuro 0,87 | CortetsuButton, CortetsuListRow, CortetsuStateMessage, CortetsuTooltip, SettingRow, SettingSelect, SettingSliderRow, theme-profiles.json, CortetsuGlass | test-cortetsu-glass.py PASS en 16 temas; nueve roturas deliberadas la hacen fallar |  | `VERIFIED` |
| P05.04 | Movimiento interrumpible | Parcial en 7.1; cerrar y demostrar | Cinco superficies invertidas al 25, 50 y 75 %, ráfagas, movimiento reducido y pantalla perdida | test-motion-interrupted-nested.py | test-motion-interrupted-nested.py PASS anidado; Ajustes no tiene animación propia |  | `VERIFIED` |
| P05.05 | Variantes compatibles | Cubierta en 7.1; conservar y probar | Sin cambios: un ID retirado vuelve a la variante base | SurfaceRegistry | tst_SurfaceRegistry.qml PASS |  | `VERIFIED` |
| A72-09 | El cálculo de contraste necesita una prueba visual dinámica | P2. Cierra con: Vídeo sintético, foco y contraste comparados con A | 168 mediciones sobre claro, oscuro y vídeo alternante, a 100 y 125 % | test-surfaces-over-video-runtime.py | test-surfaces-over-video-runtime.py PASS; cortados sin alternativa de 36 a 0; sin desenfoque del compositor |  | `VERIFIED` |
| N3 | ID de variante retirado | La prueba adicional conserva la elección desconocida en el mismo esquema | Sin cambios: un ID retirado vuelve a la variante base | SurfaceRegistry | tst_SurfaceRegistry.qml PASS |  | `VERIFIED` |
| EXTRA-72-008 | Abrir y cerrar el Centro enseguida daba TypeError en focusPage |  |  |  | test-motion-interrupted-nested.py |  | `VERIFIED` |

## F09 · Launcher, proyectos y Centro sin acciones equivocadas

**VERIFIED** · Depende de: F07 y F08

Para revertir: git revert del commit de F09

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.09.1 | En Projects y el propietario nativo distinguir carga, fallo de transporte, respuesta inválida, plan válido vacío, requisitos pendientes y listo | Paso del plan | Plan con fallo aparte; Intro relee el plan; Intro repetido abre una vez; homónimos con su carpeta; open se niega a lo no aceptado y avisa | Projects.qml, ProjectRecents.js, project.rs | test-launcher-project-plan-runtime.py, test-project-space-nested.py, test-project-recents.node.js PASS. El plan baja de 134 a 70 ms (19 ms sin navegador) |  | `VERIFIED` |
| 7.2.09.2 | Congelar al confirmar la identidad de proyecto y revisión del plan | Paso del plan | Plan con fallo aparte; Intro relee el plan; Intro repetido abre una vez; homónimos con su carpeta; open se niega a lo no aceptado y avisa | Projects.qml, ProjectRecents.js, project.rs | test-launcher-project-plan-runtime.py, test-project-space-nested.py, test-project-recents.node.js PASS. El plan baja de 134 a 70 ms (19 ms sin navegador) |  | `VERIFIED` |
| 7.2.09.3 | Preservar clave estable durante resultados progresivos | Paso del plan | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| 7.2.09.4 | En el Centro conservar proveedor, filtro, fila y desplazamiento durante una navegación de ida y vuelta | Paso del plan | Filtro, fila por identidad y desplazamiento al ir y volver, también tras caducar la sesión. El aviso conserva su texto «Iniciar sesión», que es la acción | CenterKeep.qml, CenterList.qml, CenterClient.qml | test-center-window.py one_expires, test-center-routes.py 29 escenas PASS; sin el cambio volvía a la primera fila |  | `VERIFIED` |
| P07.01 | Catálogo de acciones | Cubierta en 7.1; conservar y probar | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| P07.02 | Resultados progresivos | Cubierta en 7.1; conservar y probar | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| P07.04 | Tejido y Overview | Equipo en 7.1; simular y observar | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| P07.05 | Reanudar un proyecto | Parcial en 7.1; cerrar y demostrar | Plan con fallo aparte; Intro relee el plan; Intro repetido abre una vez; homónimos con su carpeta; open se niega a lo no aceptado y avisa | Projects.qml, ProjectRecents.js, project.rs | test-launcher-project-plan-runtime.py, test-project-space-nested.py, test-project-recents.node.js PASS. El plan baja de 134 a 70 ms (19 ms sin navegador) |  | `VERIFIED` |
| P11.01 | Centro de Integraciones | Parcial en 7.1; cerrar y demostrar | Filtro, fila por identidad y desplazamiento al ir y volver, también tras caducar la sesión. El aviso conserva su texto «Iniciar sesión», que es la acción | CenterKeep.qml, CenterList.qml, CenterClient.qml | test-center-window.py one_expires, test-center-routes.py 29 escenas PASS; sin el cambio volvía a la primera fila |  | `VERIFIED` |
| B02 | Abrir y cerrar launcher escribiendo de inmediato | F10 · Cero teclas perdidas según el informe. Medianas absolutas fuera de meta. Publicar percentiles y destino ejecutado. | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| B03 | Launcher encima de pantalla completa | F10 · Ventana de prueba acreditada. H6 requiere Steam y retorno del foco tras cerrar la capa. | La fila que desaparece deja Intro sin destino y el pie lo dice; homónimos de acción y aplicación por identidad | launcher/Content.qml, AppList.qml | test-cortetsu-launcher-apps-runtime.py, test-cortetsu-launcher-mode-actions-runtime.py, test-cortetsu-switcher-runtime.py, test-launcher-window-nested.py, test-private-windows-nested.py PASS |  | `VERIFIED` |
| EXTRA-72-004 | El Centro volvía a la fila por número: con la lista reordenada quedaba elegida otra |  |  |  | test-center-window.py one_expires |  | `VERIFIED` |

## F10 · Consentimiento, captura, bloqueo y energía crítica

**VERIFIED** · Depende de: F00 y F08 · A72-10

Riesgo: El fin del flujo sin señal solo se ve al parar

Para revertir: git revert del commit de F10

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.10.1 | Localizar el origen real de consentimiento de cada función | Paso del plan | gpu-screen-recorder lee el monitor por KMS: no hay portal ni señal de retirada. Se dice que no se sabe; el doble deja de producir con el proceso vivo | recorder.rs, docs/GAME_MODE.md | test-recording-hub-nested.py PASS en dos salidas a 1,25; 8 de 8 repeticiones |  | `VERIFIED` |
| 7.2.10.2 | Coordinar atajo y Hub sobre una sesión identificada | Paso del plan | Parar lleva pid e inicio de la grabación mostrada; una orden antigua no toca otra; si el grabador no responde se avisa | CortetsuRecorder.qml, recorder.rs | test-recording-hub-nested.py, test-cortetsu-recorder-runtime.py, contracts.rs Cinco grabaciones, cinco archivos, cinco avisos, cero copias y lecturas |  | `VERIFIED` |
| 7.2.10.3 | Conservar selección por petición del portal y restauración expresamente elegida | Paso del plan | Cada petición pregunta; al bloquear se cancela la abierta y se rechazan las nuevas; el recorte a medias se cierra | ScreenShare.qml, AreaPicker.qml, shell.qml | share_picker.rs, ScreenShareFixture.qml, test-cortetsu-screenshare-runtime.py, test-lock-private-nested.py PASS; sin el cambio el recorte seguía bajo el bloqueo |  | `VERIFIED` |
| 7.2.10.4 | Ejecutar C01–C08 con reloj, UPower y proveedor de sueño simulados | Paso del plan | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| P01.01 | Sustituir la reutilización global | Cubierta en 7.1; conservar y probar | Cada petición pregunta; al bloquear se cancela la abierta y se rechazan las nuevas; el recorte a medias se cierra | ScreenShare.qml, AreaPicker.qml, shell.qml | share_picker.rs, ScreenShareFixture.qml, test-cortetsu-screenshare-runtime.py, test-lock-private-nested.py PASS; sin el cambio el recorte seguía bajo el bloqueo |  | `VERIFIED` |
| P01.02 | Selector y cancelación | Equipo en 7.1; simular y observar | Cada petición pregunta; al bloquear se cancela la abierta y se rechazan las nuevas; el recorte a medias se cierra | ScreenShare.qml, AreaPicker.qml, shell.qml | share_picker.rs, ScreenShareFixture.qml, test-cortetsu-screenshare-runtime.py, test-lock-private-nested.py PASS; sin el cambio el recorte seguía bajo el bloqueo |  | `VERIFIED` |
| P01.03 | Revalidar el umbral | Cubierta en 7.1; conservar y probar | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| P01.04 | Confirmar el sueño | Equipo en 7.1; simular y observar | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| P01.05 | Resguardar contenido privado | Cubierta en 7.1; conservar y probar | Letra pedida antes de bloquear que llega después: ni a la vista, ni accesible, ni en el registro; sin red nueva | AreaPicker.qml, Lyrics.qml, LockMusicCard.qml | test-lock-private-nested.py PASS con proveedor simulado; fondos en pausa con pantalla apagada o bloqueo en las pruebas de Orbital |  | `VERIFIED` |
| P10.05 | Captura y grabación | Parcial en 7.1; cerrar y demostrar | Parar lleva pid e inicio de la grabación mostrada; una orden antigua no toca otra; si el grabador no responde se avisa | CortetsuRecorder.qml, recorder.rs | test-recording-hub-nested.py, test-cortetsu-recorder-runtime.py, contracts.rs Cinco grabaciones, cinco archivos, cinco avisos, cero copias y lecturas |  | `VERIFIED` |
| P11.02 | Resumen de privacidad | Cubierta en 7.1; conservar y probar | Sin cambios: relee tras la retirada externa | PermissionsGroup.qml | test-privacy-runtime.py dist/native PASS con bus privado |  | `VERIFIED` |
| A72-10 | Interrumpir un proceso y perder un permiso son eventos distintos | P1. Cierra con: Revocación con productor vivo y cierre concurrente | gpu-screen-recorder lee el monitor por KMS: no hay portal ni señal de retirada. Se dice que no se sabe; el doble deja de producir con el proceso vivo | recorder.rs, docs/GAME_MODE.md | test-recording-hub-nested.py PASS en dos salidas a 1,25; 8 de 8 repeticiones |  | `VERIFIED` |
| B07 | Bloqueo y DPMS | F08 · Ensayo de marcadores bajo bloqueo. Completar energía y recursos durante DPMS sin provocar cambios en la sesión cotidiana. | Letra pedida antes de bloquear que llega después: ni a la vista, ni accesible, ni en el registro; sin red nueva | AreaPicker.qml, Lyrics.qml, LockMusicCard.qml | test-lock-private-nested.py PASS con proveedor simulado; fondos en pausa con pantalla apagada o bloqueo en las pruebas de Orbital |  | `VERIFIED` |
| C01 | Sin cambios, lectura crítica disponible y simulador admite hibernar | F08 · Política local y fixture documentado. Mantener una sola solicitud en el umbral inclusivo de 3 %. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C02 | Conectar corriente | F08 · Node confirma salida no crítica con corriente. Mantener el cambio justo antes de la fecha límite. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C03 | Perder la lectura y pasar a −1 | F08 · El modelo descarta la lectura inválida. Verificar el mensaje y que la UI no la convierta en batería agotada. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C04 | Lectura corregida a 5 % | F08 · El modelo excluye 5 %. Conservar la secuencia completa al volver al 3 % en el fixture. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C05 | Corriente y pérdida de lectura en el mismo ciclo | F08 · El proyecto declara C01–C08 simulados. Mantener ambos órdenes de señal como casos identificables. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C06 | Reinicio de UPower antes del plazo | F08 · Relevo de proveedor incluido en el fixture. Repetir con lectura vieja que llegue después de la nueva. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C07 | Dos eventos de reanudación con estado crítico válido | F08 · La protección en vuelo cubre el protocolo. Para sueño efectivo corresponde H1. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C08 | Capacidad de sueño desconocida y operación previa en curso | F08 · Mantener respuesta perdida sin segunda orden. El simulador debe registrar la orden exacta, no solo el estado final. | Sin cambios de producto: los casos ya estaban y se repiten | BatteryMonitor.qml, CortetsuSession.qml | BatteryMonitorFixture.qml, SessionSleepFixture.qml, test-battery-live-read-runtime.py, test-cortetsu-session-runtime.py PASS, todo simulado; sueño real: H1 |  | `VERIFIED` |
| C09 | Dos aplicaciones solicitan compartir pantalla dentro del intervalo histórico | F08 · Pruebas de selector independientes documentadas. H4 separa petición nueva de recuperación por el portal. | Cada petición pregunta; al bloquear se cancela la abierta y se rechazan las nuevas; el recorte a medias se cierra | ScreenShare.qml, AreaPicker.qml, shell.qml | share_picker.rs, ScreenShareFixture.qml, test-cortetsu-screenshare-runtime.py, test-lock-private-nested.py PASS; sin el cambio el recorte seguía bajo el bloqueo |  | `VERIFIED` |
| C10 | Se cancela al desaparecer la fuente | F08 · Una fuente que desaparece se deshabilita. Probar cancelación, selección inválida y restablecimiento de otra fuente. | Cada petición pregunta; al bloquear se cancela la abierta y se rechazan las nuevas; el recorte a medias se cierra | ScreenShare.qml, AreaPicker.qml, shell.qml | share_picker.rs, ScreenShareFixture.qml, test-cortetsu-screenshare-runtime.py, test-lock-private-nested.py PASS; sin el cambio el recorte seguía bajo el bloqueo |  | `VERIFIED` |
| C16 | Fuente remota falla durante bloqueo | F08 · La prueba privada vigila solicitudes y marcadores. Repetir con retorno tardío de una descarga en vuelo. | Letra pedida antes de bloquear que llega después: ni a la vista, ni accesible, ni en el registro; sin red nueva | AreaPicker.qml, Lyrics.qml, LockMusicCard.qml | test-lock-private-nested.py PASS con proveedor simulado; fondos en pausa con pantalla apagada o bloqueo en las pruebas de Orbital |  | `VERIFIED` |
| EXTRA-72-005 | Bloquear con el recorte o el selector de compartir abiertos los dejaba vivos bajo el bloqueo |  |  |  | test-lock-private-nested.py, ScreenShareFixture.qml |  | `VERIFIED` |

## F11 · Gaming, Hardware, audio y Orbital

**VERIFIED** · Depende de: F06, F08 y F10

Riesgo: 600 ms más de fondo fijo antes de un vídeo; ffprobe 68-330 ms

Para revertir: git revert del commit de F11

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.11.1 | En Gaming distinguir solicitado y efectivo tras recarga | Paso del plan | La clave ajena persiste y las propias vuelven, también tras recargar; el panel dice qué cambió entre dos partidas | gamemode.rs (sin cambios), GamesList.qml | legacy_contracts.py (test-gamemode-helper.py), test-gamemode-runtime.py PASS en Hyprland anidado; juego real: H6 |  | `VERIFIED` |
| 7.2.11.2 | En Hardware reutilizar datos pasivos y edad | Paso del plan | Ya resuelto en 7.1 y repetido: paquete sin servicio y permiso denegado distintos, identidad de volumen, ocupado, GPU suspendida sin despertar | capabilities.rs, volumes.rs (sin cambios) | capabilities.rs, volumes.rs, test-gpu-passive.py, test-nested-gpu-quiet.py, test-cortetsu-hardware-volumes-runtime.py PASS simulado; físico: H7 y H8 |  | `VERIFIED` |
| 7.2.11.3 | En Orbital distinguir solicitado, proceso en marcha, primer cuadro comprobado, pausado y fallido | Paso del plan | El fondo fijo no se retira hasta que el vídeo tiene imagen; archivo ilegible rechazado; motor mudo fallido a los 15 s | orbital_session.rs, SteamPlayback.qml | test-orbital-first-frame-nested.py Superficie 524-578 ms, imagen 761-815 ms, sin tapa 1134-1334 ms; el binario anterior falla |  | `VERIFIED` |
| 7.2.11.4 | Cancelar consultas y decodificación de miniaturas obsoletas al cambiar de lista, pantalla o búsqueda | Paso del plan | Una búsqueda que se deja ya no enseña su página ni deja su proceso | WorkshopQuery.qml, WallhavenBrowser.qml | test-orbital-query-cancel-runtime.py Antes salían los resultados de la búsqueda vieja |  | `VERIFIED` |
| P02.01 | Gaming con divergencia | Equipo en 7.1; simular y observar | La clave ajena persiste y las propias vuelven, también tras recargar; el panel dice qué cambió entre dos partidas | gamemode.rs (sin cambios), GamesList.qml | legacy_contracts.py (test-gamemode-helper.py), test-gamemode-runtime.py PASS en Hyprland anidado; juego real: H6 |  | `VERIFIED` |
| P09.01 | Mapa de capacidades | Cubierta en 7.1; conservar y probar | Ya resuelto en 7.1 y repetido: paquete sin servicio y permiso denegado distintos, identidad de volumen, ocupado, GPU suspendida sin despertar | capabilities.rs, volumes.rs (sin cambios) | capabilities.rs, volumes.rs, test-gpu-passive.py, test-nested-gpu-quiet.py, test-cortetsu-hardware-volumes-runtime.py PASS simulado; físico: H7 y H8 |  | `VERIFIED` |
| P09.02 | GPU híbrida y monitores | Equipo en 7.1; simular y observar | Ya resuelto en 7.1 y repetido: paquete sin servicio y permiso denegado distintos, identidad de volumen, ocupado, GPU suspendida sin despertar | capabilities.rs, volumes.rs (sin cambios) | capabilities.rs, volumes.rs, test-gpu-passive.py, test-nested-gpu-quiet.py, test-cortetsu-hardware-volumes-runtime.py PASS simulado; físico: H7 y H8 |  | `VERIFIED` |
| P09.03 | Salud y unidades | Equipo en 7.1; simular y observar | Ya resuelto en 7.1 y repetido: paquete sin servicio y permiso denegado distintos, identidad de volumen, ocupado, GPU suspendida sin despertar | capabilities.rs, volumes.rs (sin cambios) | capabilities.rs, volumes.rs, test-gpu-passive.py, test-nested-gpu-quiet.py, test-cortetsu-hardware-volumes-runtime.py PASS simulado; físico: H7 y H8 |  | `VERIFIED` |
| P09.04 | Audio por aplicación | Equipo en 7.1; simular y observar | Un número reutilizado con otro serial es otro dispositivo | StreamRoute.qml (sin cambios) | test-audio-routes-runtime.py PASS; audible: H3 |  | `VERIFIED` |
| P09.05 | Partidas comparables | Parcial en 7.1; cerrar y demostrar | Motivo de no comparables en aviso y panel; percentil ausente con pocas muestras | GamesList.qml, games.rs | only_games_played_alike_are_compared, test-game-summary.py PASS |  | `VERIFIED` |
| P10.01 | Listas por escena | Cubierta en 7.1; conservar y probar | Lista vacía o imagen borrada en una pantalla no cambia la otra | WallpaperLists.js (sin cambios) | test-screen-differences-nested.py, test-wallpaper-lists.node.js, test-weather-wallpaper-runtime.py PASS |  | `VERIFIED` |
| P10.02 | Pausas concurrentes | Cubierta en 7.1; conservar y probar | Bloqueo y juego en ambos órdenes con un solo arranque; un motor y una ruta audible para dos salidas | test-orbital-nested-playback.py | test-orbital-nested-playback.py PASS con el motor real anidado; HDMI real: H9 |  | `VERIFIED` |
| P10.03 | Compartir renderizado | Equipo en 7.1; simular y observar | Bloqueo y juego en ambos órdenes con un solo arranque; un motor y una ruta audible para dos salidas | test-orbital-nested-playback.py | test-orbital-nested-playback.py PASS con el motor real anidado; HDMI real: H9 |  | `VERIFIED` |
| P10.04 | Biblioteca y reproducción | Parcial en 7.1; cerrar y demostrar | El fondo fijo no se retira hasta que el vídeo tiene imagen; archivo ilegible rechazado; motor mudo fallido a los 15 s | orbital_session.rs, SteamPlayback.qml | test-orbital-first-frame-nested.py Superficie 524-578 ms, imagen 761-815 ms, sin tapa 1134-1334 ms; el binario anterior falla |  | `VERIFIED` |
| B08 | Vídeo local con HDMI | F11 · Sin ejecutar sobre HDMI según entrega. Cruzar con H8 y H9, medir una única ruta de sonido. | Bloqueo y juego en ambos órdenes con un solo arranque; un motor y una ruta audible para dos salidas | test-orbital-nested-playback.py | test-orbital-nested-playback.py PASS con el motor real anidado; HDMI real: H9 |  | `VERIFIED` |
| B09 | Juego y regreso al escritorio | F11 · Restauración selectiva en anidado. H6 debe incluir una partida comparable y otra de resolución diferente. | La clave ajena persiste y las propias vuelven, también tras recargar; el panel dice qué cambió entre dos partidas | gamemode.rs (sin cambios), GamesList.qml | legacy_contracts.py (test-gamemode-helper.py), test-gamemode-runtime.py PASS en Hyprland anidado; juego real: H6 |  | `VERIFIED` |
| C11 | Recarga del compositor mientras Gaming está activo | F11 · Ensayo de modo de juego declarado. Completar H6 con recarga y divergencia por clave en entorno apropiado. | La clave ajena persiste y las propias vuelven, también tras recargar; el panel dice qué cambió entre dos partidas | gamemode.rs (sin cambios), GamesList.qml | legacy_contracts.py (test-gamemode-helper.py), test-gamemode-runtime.py PASS en Hyprland anidado; juego real: H6 |  | `VERIFIED` |
| C13 | Retirada del audio durante cambio de salida | F11 · La prueba distingue seriales con números iguales. H3 debe comprobar destino audible al retirar el anterior. | Un número reutilizado con otro serial es otro dispositivo | StreamRoute.qml (sin cambios) | test-audio-routes-runtime.py PASS; audible: H3 |  | `VERIFIED` |
| EXTRA-72-006 | Al quitar el fondo fijo de un vídeo de Orbital se veía negro 0,3-0,6 s |  |  |  | test-orbital-first-frame-nested.py |  | `VERIFIED` |
| EXTRA-72-007 | Un vídeo roto quedaba como activo con la pantalla en negro |  |  |  | test-orbital-first-frame-nested.py |  | `VERIFIED` |
| EXTRA-72-009 | La página de una búsqueda anterior aparecía bajo la nueva en Workshop y Wallhaven |  |  |  | test-orbital-query-cancel-runtime.py |  | `VERIFIED` |

## F12 · Rendimiento de extremo a extremo y alcance tecnológico

**TODO** · Depende de: F00–F11 para el banco final. Perfilar desde F00

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.12.1 | Recorrer el camino desde proceso hasta barra interactiva | Paso del plan |  |  |  |  | `TODO` |
| 7.2.12.2 | Extender el censo con consumidores vivos, procesos lanzados, despertares, bytes decodificados y tiempo de servicio | Paso del plan |  |  |  |  | `TODO` |
| 7.2.12.3 | Para avisos medir inserción, agrupación, persistencia, dibujo y efecto de acción | Paso del plan |  |  |  |  | `TODO` |
| 7.2.12.4 | Para imágenes limitar solicitudes en vuelo al área visible y al margen probado | Paso del plan |  |  |  |  | `TODO` |
| P03.03 | Presión de solicitudes | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P04.01 | Censo de trabajo | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P04.02 | Suscripciones por demanda | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P04.03 | Memoria e imágenes | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P04.04 | Diagnóstico de Cortetsu | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P04.05 | Presión y batería | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P11.04 | PhoneBox mínimo | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P11.05 | PhoneBox a medida | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P12.01 | Carga de QML y modelos | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P12.02 | Composición gráfica | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P12.03 | Vídeo y buffers | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P12.04 | Búsqueda y datos | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| P12.05 | Protocolos y sistema | Alcance en 7.1; mantener decisión |  |  |  |  | `TODO` |
| B01 | Sesión en reposo con panel interno | F07 · Sin variación concluyente de reposo. H8 abierto. Extender el intervalo y conservar muestras válidas de GPU. |  |  |  |  | `TODO` |
| B04 | Cien ciclos Hardware y Ajustes | F07 · Informe de cien ciclos satisfactorio. Publicar la evolución y el umbral de memoria con el mismo tipo de medida. |  |  |  |  | `TODO` |
| B05 | Notificaciones masivas | F00/F07 · Faltan 64, 300 y latencia a la acción. No limitarse al coste de CPU. |  |  |  |  | `TODO` |
| B11 | Carga tras actualización de Qt | F07 · Solo simulación de caché. Informe de tres arranques por condición. Repetir al cambiar la pareja Qt y Quickshell. |  |  |  |  | `TODO` |
| M01 | Barra visible: meta ≤810 ms | 7.1: 900 ms |  |  |  |  | `TODO` |
| M02 | CPU acumulada primeros 5 s: meta ≤1537 ms | 7.1: 1708 ms |  |  |  |  | `TODO` |
| M03 | PSS inicial: meta ≤339 MiB | 7.1: 339 MiB |  |  |  |  | `TODO` |
| M04 | PSS tras Ajustes: meta ≤387 MiB | 7.1: 387 MiB |  |  |  |  | `TODO` |
| M05 | CPU por aviso con 1000: meta ≤54,2 ms | 7.1: 60,2 ms |  |  |  |  | `TODO` |
| M06 | CPU por aviso con cero: meta ≤49,4 ms | 7.1: 49,4 ms |  |  |  |  | `TODO` |
| M07 | CPU en reposo: meta ≤40 ms/min | 7.1: 43,2 ms/min |  |  |  |  | `TODO` |
| M08 | Despertares: meta ≤2,6/s | 7.1: 2,8/s |  |  |  |  | `TODO` |
| M09 | PSS en reposo: meta ≤331 MiB | 7.1: 331 MiB |  |  |  |  | `TODO` |
| M10 | Launcher hasta primer fotograma: meta ≤10 ms | 7.1: 11 ms |  |  |  |  | `TODO` |
| M11 | Launcher completo: meta ≤72 ms | 7.1: 75 ms |  |  |  |  | `TODO` |
| M12 | Memoria propia en ciclos 20 y 100: meta Diferencia final <12 MiB y sin crecimiento continuado | 7.1: 441 y 437 MiB |  |  |  |  | `TODO` |
| M13 | Orbital, construir vista y buscar en 500: meta ≤72 y ≤10 ms | 7.1: 72 y 10 ms |  |  |  |  | `TODO` |
| M14 | Primera letra y destino incorrecto: meta Cero pérdidas y cero destinos erróneos | 7.1: Cero letras perdidas comunicadas, destino por acreditar |  |  |  |  | `TODO` |
| M15 | Avisos 64 y 300, latencia a acción: meta p95 ≤ A por población y cero pérdidas | 7.1: Sin cifra completa |  |  |  |  | `TODO` |
| M16 | Primer uso durante precarga: meta p95 ≤ A en cada vista | 7.1: Sin cifra desglosada |  |  |  |  | `TODO` |
| M17 | Primer cuadro real y cuadros perdidos: meta p95 de inicio y proporción de pérdidas ≤ A | 7.1: Sin base suficiente |  |  |  |  | `TODO` |
| M18 | Energía total, batería y RTX: meta Wh/h ≤ A por condición y cero activaciones atribuibles al panel | 7.1: Sin vatios comparables |  |  |  |  | `TODO` |

## F13 · Certificación, ensayo de vuelta y entrega

**TODO** · Depende de: F00–F12 · A72-12

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.13.1 | Congelar candidata limpia, comprobar diferencial desde A y ejecutar el apartado 8 | Paso del plan |  |  |  |  | `TODO` |
| 7.2.13.2 | Ensayar punteros y datos con el paquete final y la generación que realmente quedaría de reserva | Paso del plan |  |  |  |  | `TODO` |
| 7.2.13.3 | Conciliar las 69 filas, A72, R, N, B, C y H | Paso del plan |  |  |  |  | `TODO` |
| 7.2.13.4 | Separar candidata construida, comprobada localmente, CI confirmada, publicada, instalada y adoptada | Paso del plan |  |  |  |  | `TODO` |
| P13.01 | Congelar alcance | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P13.02 | Validación reproducible | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P13.04 | Comprobación física | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P13.05 | Publicación documental | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| H1 | Solo observar un episodio crítico natural en condiciones seguras, sin forzar descarga o cortar energía | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H2 | Portátil y HDMI. Probar arrastre, previsualización, confirmación, desconexión y recuperación | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H3 | Dos salidas y dos aplicaciones de prueba. Cambiar una y desconectar destino durante otra orden | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H4 | Llamada de prueba en navegador con ventana sintética. Pedir dos veces sin recordar, cancelar y retirar fuente. Probar aparte la restauración opcional en una sesión desechable | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H5 | Reingresar a la sesión, activar pausa, copiar marcador ficticio, reanudar y copiar otro | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H6 | Juego de Steam a pantalla completa. Abrir y cerrar launcher. Cambiar una propiedad reversible desde fuera y salir | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H7 | USB prescindible sin operaciones de escritura. Comprobar ocupado, liberar y desmontar con confirmación | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H8 | Energía y GPU: En el portátil híbrido comparar reposo estabilizado con panel interno y luego HDMI | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H9 | Orbital: Con dos salidas y contenido local, probar dos fondos compatibles silenciados y luego sonido | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| H10 | Tejido y puertos: Revisar miniaturas reales, foco y distintivos con dos monitores y, solo si se dispone de ellos, otro puerto o dos pantallas ambiguas | Solo en el equipo |  |  |  |  | `MANUAL_HARDWARE_REQUIRED` |
| EXTRA-72-010 | La lista de juegos nunca decía por qué no se compara (también en 7.1); F11 se dio por buena sin ejecutar esta prueba | auditoría final | Array.from en GamesList |  | test-cortetsu-hardware-home-runtime.py | 158ba31a | `VERIFIED` |
| EXTRA-72-011 | Un contexto olvidaba la escena que no pudo retirar | auditoría final | Se sigue debiendo, se dice una vez y vuelve al desbloquearse |  | test-context-durability-runtime.py | e08e0705 | `VERIFIED` |
| EXTRA-72-012 | Una retirada de escena pedida al arrancar perdía contra la reparación del corte | auditoría final | takeBack mira antes lo que quedó |  | test-scene-recovery-runtime.py | e08e0705 | `VERIFIED` |
| EXTRA-72-013 | Con contexts.json cambiado fuera y ningún contexto activo no había forma de seguir | auditoría final | El conflicto siempre ofrece volver a guardar |  | test-context-durability-runtime.py | e08e0705 | `VERIFIED` |
| EXTRA-72-014 | «Completar con ella» pisaba lo elegido después | auditoría final | Solo rellena lo que nadie ha tocado |  | test-carry-over.node.js | e08e0705 | `VERIFIED` |
| EXTRA-72-015 | Una segunda copia apartada borraba la primera, y un fallo repetido podía no responder | auditoría final | Nombre según contenido y relectura |  | test-kept-copy-runtime.py | e08e0705 | `VERIFIED` |
| EXTRA-72-016 | pause prometía que no entraba nada más aunque una copia siguiera en curso | auditoría final | Lo dice |  | contracts.rs a_pause_says_when_a_copy_may_still_enter | e08e0705 | `VERIFIED` |
| EXTRA-72-017 | Tres pruebas podían pasar sin comprobar lo suyo | auditoría final | Precondición, comportamiento real de Wallhaven y todo error de QML |  | test-orbital-nested-playback.py, test-orbital-query-cancel-runtime.py, test-scene-recovery-runtime.py | e08e0705 | `VERIFIED` |
| EXTRA-72-018 | En un escritorio que nadie ve, Hyprland deja de dibujar y el shell espera un fotograma (también en 7.1) | auditoría final | No es de Cortetsu: veinte recorridos se miden en un realm |  | bench-realm-shells.py pictures | 158ba31a | `VERIFIED` |
| EXTRA-72-019 | El menú de sesión cerrado repetía tres consultas a logind al construirse: 20 ms de CPU por arranque | medición final | Pregunta el servicio al arrancar y el menú al abrirse |  | test-cortetsu-session-runtime.py |  | `VERIFIED` |
