# Cortetsu 7.2: registro de cumplimiento

Cada requisito del plan maestro, con su prueba y su estado. Los pasos llevan el número
del plan (7.2.NN.N), las tareas su ficha (P), y detrás van hallazgos (A72), regresiones
(R, N), bancos (B), casos (C), medidas (M) y comprobaciones en el equipo (H).

Estados: `TODO`, `IN_PROGRESS`, `IMPLEMENTED`, `VERIFIED`, `ALREADY_RESOLVED`,
`REJECTED_WITH_EVIDENCE`, `BLOCKED_EXTERNAL`, `MANUAL_HARDWARE_REQUIRED`.

## F00 · Referencia reproducible y contratos de entrega

**TODO** · Depende de: Inicio · A72-12

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.00.1 | Congelar A en un worktree limpio y registrar la generación instalada y la reserva observadas sin alterarlas | Paso del plan |  |  |  |  | `TODO` |
| 7.2.00.2 | Añadir al banco un comparador separado del recolector | Paso del plan |  |  |  |  | `TODO` |
| 7.2.00.3 | Clasificar cada prueba del índice por dependencias, escalas admitidas y proveedor real o simulado | Paso del plan |  |  |  |  | `TODO` |
| P00.01 | Inventario de ejecución | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P00.02 | Mapa de responsabilidades | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P00.03 | Banco mínimo | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-12 | Evidencia trazable de entrega | P1. Cierra con: Manifiesto por árbol, paquete, banco y validación |  |  |  |  | `TODO` |
| N6 | GPU ausente tratada como cero y poblaciones cambiantes | Test Python satisfactorio. El banco restaura y comprueba conteo, guarda muestras de avisos |  |  |  |  | `TODO` |

## F01 · Portapapeles coordinado y caducidad fiable

**TODO** · Depende de: F00 · A72-08 · P0

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.01.1 | Construir una barrera de prueba dentro del doble del barrido tras leer X | Paso del plan |  |  |  |  | `TODO` |
| 7.2.01.2 | Eliminar la rama de escritura desprotegida | Paso del plan |  |  |  |  | `TODO` |
| 7.2.01.3 | Separar clave imposible de leer y ausencia confirmada | Paso del plan |  |  |  |  | `TODO` |
| 7.2.01.4 | Validar estructura y tipos de la respuesta en ClipboardGuard antes de publicarla | Paso del plan |  |  |  |  | `TODO` |
| P11.03 | Avisos y portapapeles | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-08 | El portapapeles puede saltarse su propio bloqueo | P0. Cierra con: Cero escrituras sin turno y cero pérdidas silenciosas |  |  |  |  | `TODO` |
| R6 | Copia y barrido simultáneos | Bloqueo y detección de terceros implementados para el recorrido normal |  |  |  |  | `TODO` |
| N4 | Respuesta rota detiene la cola | finally asegura la continuación |  |  |  |  | `TODO` |
| N8 | Se da por cubierta toda la vigilancia con un tipo | El ayudante identifica dos tipos, mezcla y ausencias |  |  |  |  | `TODO` |

## F02 · Bibliotecas que conservan lo desconocido

**TODO** · Depende de: F00 · A72-03 y A72-04

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.02.1 | Construir un corpus versionado por dominio | Paso del plan |  |  |  |  | `TODO` |
| 7.2.02.2 | Hacer que cada parser entregue estado, datos utilizables y motivos por registro | Paso del plan |  |  |  |  | `TODO` |
| 7.2.02.3 | Reservar todas las identidades originales antes de proponer sustitutas | Paso del plan |  |  |  |  | `TODO` |
| 7.2.02.4 | Releer versión y contenido inmediatamente antes de confirmar | Paso del plan |  |  |  |  | `TODO` |
| P03.04 | Migración de datos | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P06.05 | Biblioteca e intercambio | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P08.02 | Editor de reglas | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-03 | Metadatos de biblioteca descartados sin aviso | P1. Cierra con: Metadatos conservados o biblioteca protegida con omisiones visibles |  |  |  |  | `TODO` |
| A72-04 | Una regla desconocida puede recuperar un ID repetido al serializar | P1. Cierra con: Dos ciclos sin identidad duplicada ni regla ambigua ejecutada |  |  |  |  | `TODO` |
| R2 | Bibliotecas inválidas aceptadas | Las entradas originales quedan en broken, empty, partial o future |  |  |  |  | `TODO` |
| N1 | Esquema inválido de reglas | La sonda rechaza esquema negativo y ausente. El borrador no debe vigilar antes de guardar |  |  |  |  | `TODO` |
| N2 | Archivo de escena vacío | StoredFile devuelve empty y el propietario distingue inexistencia |  |  |  |  | `TODO` |

## F03 · Respaldo verificable y retorno entre generaciones

**TODO** · Depende de: F02 · A72-02

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.03.1 | Validar por campo antes de mezclar | Paso del plan |  |  |  |  | `TODO` |
| 7.2.03.2 | Adjuntar procedencia compatible a la copia privada, con versión, revisión de origen e identidad local de perfil sin rutas visibles | Paso del plan |  |  |  |  | `TODO` |
| 7.2.03.3 | Exponer por separado el resultado de CortetsuConfig y KeptCopy | Paso del plan |  |  |  |  | `TODO` |
| 7.2.03.4 | En entorno aislado ensayar 7.1 → candidata → 7.1 → candidata y añadir la generación de reserva real identificada en F00 si difiere | Paso del plan |  |  |  |  | `TODO` |
| P00.04 | Ensayo de vuelta | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P13.03 | Prueba de migración y vuelta | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-02 | La copia de compatibilidad admite una estructura interna inválida | P1. Cierra con: Nulo, copia ajena y escritura rechazada sin corromper preferencias |  |  |  |  | `TODO` |
| R7 | Guardado de una versión anterior | El ensayo amplió campos y usa la base de reserva actual |  |  |  |  | `TODO` |

## F04 · Escenas recuperables incluso tras dos interrupciones

**TODO** · Depende de: F02 y F03 · A72-01

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.04.1 | Introducir la tabla de recuperación del apartado 3 en DesktopScenes | Paso del plan |  |  |  |  | `TODO` |
| 7.2.04.2 | Si ambos ID y estado coinciden, terminar sin nuevo paso | Paso del plan |  |  |  |  | `TODO` |
| 7.2.04.3 | Distinguir vista previa reversible de aplicación permanente | Paso del plan |  |  |  |  | `TODO` |
| 7.2.04.4 | Resolver monitores por identidad y rol inequívocos | Paso del plan |  |  |  |  | `TODO` |
| P06.01 | Modelo de escena | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P06.03 | Vista previa reversible | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P06.04 | Hotplug y puertos | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| A72-01 | Confirmación y recuperación de escena pueden divergir | P1. Cierra con: Dos recursos releídos y segunda caída sin perder intención ni inversa |  |  |  |  | `TODO` |
| R4 | Escena anunciada antes de guardarse | Se añadió intención, revisión y acuse en la ruta ordinaria |  |  |  |  | `TODO` |
| N7 | Deshacer pierde el paso | La ruta ordinaria conserva el paso hasta finish con éxito |  |  |  |  | `TODO` |
| B12 | Desconectar y recuperar una salida con escena activa | F04 · Anidado documentado. H2 y segundo corte durante recuperación son pruebas distintas. |  |  |  |  | `TODO` |
| C14 | Reinicio con escena incompatible | F01/F04 · Las entradas inválidas originales ya están protegidas. Agregar metadatos, duplicado opaco y fallo al volver a guardar la intención. |  |  |  |  | `TODO` |

## F05 · Contextos explicables y protocolo compartido

**TODO** · Depende de: F04 · A72-07 y A72-11

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.05.1 | Preparar y validar todos los objetivos antes de abandonar el contexto actual | Paso del plan |  |  |  |  | `TODO` |
| 7.2.05.2 | Registrar inversa mínima antes del efecto reversible y confirmar el resultado de contexts.json tras él | Paso del plan |  |  |  |  | `TODO` |
| 7.2.05.3 | Procesar A → B → A con respuestas fuera de orden | Paso del plan |  |  |  |  | `TODO` |
| 7.2.05.4 | Compartir tabla de pruebas del borrador, confirmado, conflicto, rechazo, reintento y descarte entre reglas y escenas | Paso del plan |  |  |  |  | `TODO` |
| P03.01 | Lecturas tipadas | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P03.02 | Operaciones largas | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P03.05 | Decisión arquitectónica | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P08.01 | Inspector de decisiones | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P08.03 | Simulación sin efectos | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P08.04 | Activación por etapas | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P08.05 | Historial local mínimo | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| A72-07 | El resultado del contexto necesita distinguir aplicación y persistencia | P1. Cierra con: Reintentar registro no repite ningún efecto |  |  |  |  | `TODO` |
| A72-11 | Duplicación del ciclo de guardado confirmado | P2. Cierra con: Misma tabla para dos propietarios y justificación de extraer o conservar |  |  |  |  | `TODO` |
| R3 | Resultado terminal reemplazado | El control positivo conserva applied. Se mantiene la conclusión de que el reductor no fallaba |  |  |  |  | `TODO` |
| R5 | Efectos antes de validar escena | La preparación ahora precede a la desactivación y la continuación espera a la escena |  |  |  |  | `TODO` |
| C15 | Regla produce otra vez el evento que la originó | F05 · Node verifica ciclos, límite y explicación. Mantener observación de efectos externos nulos durante la simulación. |  |  |  |  | `TODO` |

## F06 · Red fiable y reconexión de proveedores

**TODO** · Depende de: F00 y contrato de lecturas de F05 · A72-05

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.06.1 | Entregar integridad de tabla y de fila por separado | Paso del plan |  |  |  |  | `TODO` |
| 7.2.06.2 | Calcular tasas entre dos muestras válidas de la misma época | Paso del plan |  |  |  |  | `TODO` |
| 7.2.06.3 | Vincular consultas de NetworkManager, Bluetooth e Hyprland a instancia y solicitud | Paso del plan |  |  |  |  | `TODO` |
| 7.2.06.4 | Mantener foco por identidad | Paso del plan |  |  |  |  | `TODO` |
| P02.02 | Tráfico por interfaz | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P02.03 | Rutas físicas y VPN | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P02.04 | Red y Bluetooth | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P02.05 | Sesión del compositor | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-05 | Una fila de red cortada puede simular la retirada de una interfaz | P1. Cierra con: TX truncado mantiene hueco y recuperación sin pico |  |  |  |  | `TODO` |
| R1 | Suma de VPN desconocida | Sonda satisfactoria. El total queda ausente y la fila física permanece en 10 B/s |  |  |  |  | `TODO` |
| N5 | Clasificación tardía no actualiza tasas | La sonda conserva huecos y actualiza solo la muestra actual |  |  |  |  | `TODO` |
| B10 | Red cambiante con túnel | F03 · R1 y N5 reproducidos. Agregar fila truncada, TX inválido y sustitución de un enlace con el mismo nombre. |  |  |  |  | `TODO` |
| C12 | Respuesta vieja después de un cambio de red | F03 · Wi-Fi y Bluetooth tienen casos tardíos. Repetir cambio combinado de instancia y destino, no solo alimentación. |  |  |  |  | `TODO` |

## F07 · Hub adaptable y acceso fiable a Más

**TODO** · Depende de: F00 · A72-06

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.07.1 | Convertir el ejemplo en una prueba pura con 540 útiles, modo 270, estado 260, aplicaciones 90, bandeja 90, multimedia 120, botón 40 y separaciones 8 y 6 | Paso del plan |  |  |  |  | `TODO` |
| 7.2.07.2 | Mantener orden elegido | Paso del plan |  |  |  |  | `TODO` |
| 7.2.07.3 | Conservar una fuente de acciones, una aparición interactiva por ID y el distintivo de estado relevante en la variante compacta | Paso del plan |  |  |  |  | `TODO` |
| 7.2.07.4 | Instrumentar en prueba rectángulo local y global, escala, orientación, máscara y receptor del evento | Paso del plan |  |  |  |  | `TODO` |
| P06.02 | Lienzo y teclado | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P07.03 | Hub y popouts | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| A72-06 | El Hub agota sus opciones de plegado y queda el caso «Más» a escala mixta | P1. Cierra con: Margen válido y clic demostrado en las dos parejas de escalas |  |  |  |  | `TODO` |
| B06 | Pantallas 1 y 1,5, luego 1,25 y 2 | F09/F10 · Tres recorridos informados con ambas parejas. Aislar Más con puntero, salida secundaria y popout. |  |  |  |  | `TODO` |

## F08 · Diseño, lectura y movimiento del escritorio

**TODO** · Depende de: F07 y estados F01–F06 · A72-09

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.08.1 | Aplicar los contratos de diseño del apartado 5 a controles compartidos | Paso del plan |  |  |  |  | `TODO` |
| 7.2.08.2 | Producir escenas sintéticas fijas con fondo claro, oscuro y vídeo local alternante | Paso del plan |  |  |  |  | `TODO` |
| 7.2.08.3 | Probar FocusKeeper y el host de popups al filtrar el ID actual, cerrar desde submenú, perder la pantalla y reabrir durante salida | Paso del plan |  |  |  |  | `TODO` |
| 7.2.08.4 | Interrumpir entrada y salida al 25, 50 y 75 % de su duración | Paso del plan |  |  |  |  | `TODO` |
| P05.01 | Tokens semánticos | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P05.02 | Material y profundidad | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P05.03 | Primitivos y estados | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P05.04 | Movimiento interrumpible | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P05.05 | Variantes compatibles | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| A72-09 | El cálculo de contraste necesita una prueba visual dinámica | P2. Cierra con: Vídeo sintético, foco y contraste comparados con A |  |  |  |  | `TODO` |
| N3 | ID de variante retirado | La prueba adicional conserva la elección desconocida en el mismo esquema |  |  |  |  | `TODO` |

## F09 · Launcher, proyectos y Centro sin acciones equivocadas

**TODO** · Depende de: F07 y F08

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.09.1 | En Projects y el propietario nativo distinguir carga, fallo de transporte, respuesta inválida, plan válido vacío, requisitos pendientes y listo | Paso del plan |  |  |  |  | `TODO` |
| 7.2.09.2 | Congelar al confirmar la identidad de proyecto y revisión del plan | Paso del plan |  |  |  |  | `TODO` |
| 7.2.09.3 | Preservar clave estable durante resultados progresivos | Paso del plan |  |  |  |  | `TODO` |
| 7.2.09.4 | En el Centro conservar proveedor, filtro, fila y desplazamiento durante una navegación de ida y vuelta | Paso del plan |  |  |  |  | `TODO` |
| P07.01 | Catálogo de acciones | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P07.02 | Resultados progresivos | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P07.04 | Tejido y Overview | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P07.05 | Reanudar un proyecto | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P11.01 | Centro de Integraciones | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| B02 | Abrir y cerrar launcher escribiendo de inmediato | F10 · Cero teclas perdidas según el informe. Medianas absolutas fuera de meta. Publicar percentiles y destino ejecutado. |  |  |  |  | `TODO` |
| B03 | Launcher encima de pantalla completa | F10 · Ventana de prueba acreditada. H6 requiere Steam y retorno del foco tras cerrar la capa. |  |  |  |  | `TODO` |

## F10 · Consentimiento, captura, bloqueo y energía crítica

**TODO** · Depende de: F00 y F08 · A72-10

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.10.1 | Localizar el origen real de consentimiento de cada función | Paso del plan |  |  |  |  | `TODO` |
| 7.2.10.2 | Coordinar atajo y Hub sobre una sesión identificada | Paso del plan |  |  |  |  | `TODO` |
| 7.2.10.3 | Conservar selección por petición del portal y restauración expresamente elegida | Paso del plan |  |  |  |  | `TODO` |
| 7.2.10.4 | Ejecutar C01–C08 con reloj, UPower y proveedor de sueño simulados | Paso del plan |  |  |  |  | `TODO` |
| P01.01 | Sustituir la reutilización global | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P01.02 | Selector y cancelación | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P01.03 | Revalidar el umbral | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P01.04 | Confirmar el sueño | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P01.05 | Resguardar contenido privado | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P10.05 | Captura y grabación | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P11.02 | Resumen de privacidad | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| A72-10 | Interrumpir un proceso y perder un permiso son eventos distintos | P1. Cierra con: Revocación con productor vivo y cierre concurrente |  |  |  |  | `TODO` |
| B07 | Bloqueo y DPMS | F08 · Ensayo de marcadores bajo bloqueo. Completar energía y recursos durante DPMS sin provocar cambios en la sesión cotidiana. |  |  |  |  | `TODO` |
| C01 | Sin cambios, lectura crítica disponible y simulador admite hibernar | F08 · Política local y fixture documentado. Mantener una sola solicitud en el umbral inclusivo de 3 %. |  |  |  |  | `TODO` |
| C02 | Conectar corriente | F08 · Node confirma salida no crítica con corriente. Mantener el cambio justo antes de la fecha límite. |  |  |  |  | `TODO` |
| C03 | Perder la lectura y pasar a −1 | F08 · El modelo descarta la lectura inválida. Verificar el mensaje y que la UI no la convierta en batería agotada. |  |  |  |  | `TODO` |
| C04 | Lectura corregida a 5 % | F08 · El modelo excluye 5 %. Conservar la secuencia completa al volver al 3 % en el fixture. |  |  |  |  | `TODO` |
| C05 | Corriente y pérdida de lectura en el mismo ciclo | F08 · El proyecto declara C01–C08 simulados. Mantener ambos órdenes de señal como casos identificables. |  |  |  |  | `TODO` |
| C06 | Reinicio de UPower antes del plazo | F08 · Relevo de proveedor incluido en el fixture. Repetir con lectura vieja que llegue después de la nueva. |  |  |  |  | `TODO` |
| C07 | Dos eventos de reanudación con estado crítico válido | F08 · La protección en vuelo cubre el protocolo. Para sueño efectivo corresponde H1. |  |  |  |  | `TODO` |
| C08 | Capacidad de sueño desconocida y operación previa en curso | F08 · Mantener respuesta perdida sin segunda orden. El simulador debe registrar la orden exacta, no solo el estado final. |  |  |  |  | `TODO` |
| C09 | Dos aplicaciones solicitan compartir pantalla dentro del intervalo histórico | F08 · Pruebas de selector independientes documentadas. H4 separa petición nueva de recuperación por el portal. |  |  |  |  | `TODO` |
| C10 | Se cancela al desaparecer la fuente | F08 · Una fuente que desaparece se deshabilita. Probar cancelación, selección inválida y restablecimiento de otra fuente. |  |  |  |  | `TODO` |
| C16 | Fuente remota falla durante bloqueo | F08 · La prueba privada vigila solicitudes y marcadores. Repetir con retorno tardío de una descarga en vuelo. |  |  |  |  | `TODO` |

## F11 · Gaming, Hardware, audio y Orbital

**TODO** · Depende de: F06, F08 y F10

| ID | Qué pide | Cómo estaba | Qué hay ahora | Archivos | Prueba y resultado | Commit | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7.2.11.1 | En Gaming distinguir solicitado y efectivo tras recarga | Paso del plan |  |  |  |  | `TODO` |
| 7.2.11.2 | En Hardware reutilizar datos pasivos y edad | Paso del plan |  |  |  |  | `TODO` |
| 7.2.11.3 | En Orbital distinguir solicitado, proceso en marcha, primer cuadro comprobado, pausado y fallido | Paso del plan |  |  |  |  | `TODO` |
| 7.2.11.4 | Cancelar consultas y decodificación de miniaturas obsoletas al cambiar de lista, pantalla o búsqueda | Paso del plan |  |  |  |  | `TODO` |
| P02.01 | Gaming con divergencia | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P09.01 | Mapa de capacidades | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P09.02 | GPU híbrida y monitores | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P09.03 | Salud y unidades | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P09.04 | Audio por aplicación | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P09.05 | Partidas comparables | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| P10.01 | Listas por escena | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P10.02 | Pausas concurrentes | Cubierta en 7.1; conservar y probar |  |  |  |  | `TODO` |
| P10.03 | Compartir renderizado | Equipo en 7.1; simular y observar |  |  |  |  | `TODO` |
| P10.04 | Biblioteca y reproducción | Parcial en 7.1; cerrar y demostrar |  |  |  |  | `TODO` |
| B08 | Vídeo local con HDMI | F11 · Sin ejecutar sobre HDMI según entrega. Cruzar con H8 y H9, medir una única ruta de sonido. |  |  |  |  | `TODO` |
| B09 | Juego y regreso al escritorio | F11 · Restauración selectiva en anidado. H6 debe incluir una partida comparable y otra de resolución diferente. |  |  |  |  | `TODO` |
| C11 | Recarga del compositor mientras Gaming está activo | F11 · Ensayo de modo de juego declarado. Completar H6 con recarga y divergencia por clave en entorno apropiado. |  |  |  |  | `TODO` |
| C13 | Retirada del audio durante cambio de salida | F11 · La prueba distingue seriales con números iguales. H3 debe comprobar destino audible al retirar el anterior. |  |  |  |  | `TODO` |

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
