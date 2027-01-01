# ADR-012: lecturas y peticiones con las mismas palabras, sin un servicio común

- Estado: aceptado (Cortetsu 7.0, 2026-12-31)
- Ámbito: `services/Reading.js`, `services/GameMode.qml`, `services/ConnectivityWifi.qml`

## Contexto

Cada servicio decía a su manera qué sabía y qué fue de lo pedido. El modo juego
llamaba «activo» a lo que ponía en su archivo aunque Hyprland tuviera otra cosa, y la
lista de redes daba por terminada la búsqueda al pasar 8 s, hubiera búsqueda o no.

## Decisión

- `Reading.js` es una biblioteca pura con dos cosas: la lectura (fuente, instancia,
  revisión, objeto, reloj monotónico, calidad, valor y motivo) y la petición
  (`sent`, `accepted` y un único final: `applied`, `divergent`, `partial`, `failed`
  o `cancelled`).
- La calidad describe la lectura. Que el valor no sea el deseado se dice aparte, con
  `divergent`: una lectura buena puede mostrar que algo no está aplicado.
- Una lectura de otra instancia se descarta aunque su revisión sea mayor.
- Que el transporte acepte una petición no la da por hecha.
- Cada servicio conserva su transporte, sus esperas y su cola. El protocolo público
  (IPC v1) no cambia y sigue siendo de solo lectura.

## En qué se parecen y en qué no los dos pilotos

| | Modo juego | Wi-Fi |
| --- | --- | --- |
| Quién confirma | el ayudante relee las opciones en Hyprland | NetworkManager, por eventos |
| Instancia | la firma de Hyprland | el proceso del shell |
| `partial` | reversión sin confirmar (`RECOVERY_REQUIRED`) | no existe |
| `divergent` | una opción cambiada por fuera | no existe |
| Cancelar | no se ofrece: el ayudante termina en milisegundos | no se ofrece: activar una red no se puede deshacer a medias |

Coinciden en el orden, en los errores y en un solo resultado final, así que
comparten el vocabulario y la función que avanza la petición.

## Qué comparten los tres que guardan un archivo (7.2, A72-11)

Reglas, escenas y contextos escriben por `GuardedFile.qml`: comprobar el disco, escribir,
releer, conflicto y cola. Reglas y escenas repiten además unas diez líneas de borrador
(`store`, `retry`, `discard`, `pending`). Se dejan en cada uno:

- apagar una regla vale desde ya aunque no se guarde, y una escena espera;
- una escena tiene un segundo archivo y su propia recuperación;
- una pieza común necesitaría preguntar quién la usa, y serían más ramas que ahora.

Lo que se comparte es la prueba: `test-library-drafts-runtime.py` pasa la misma tabla por los
dos. Un contexto no tiene borrador: ya está aplicado, y solo puede faltar escribirlo.

## Alternativas descartadas

- Un servicio general de operaciones: sería otra autoridad y otro fallo posible.
- Llevar estos campos al IPC v1: nadie los pide fuera del shell.
- Convertir todos los servicios a la vez. Los demás se pasan cuando haya que tocarlos.

## Cómo volver atrás

Los campos `reading` y `operation` son añadidos: quitarlos no cambia ninguna orden.
