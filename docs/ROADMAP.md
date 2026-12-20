# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente

Sin misión abierta. Cortetsu 4.0 (F0 a F5) está cerrada por decisión de Dilan
el 2026-12-20; el estado por fase y la matriz de 1272 propuestas están en
[roadmap/4.0-borrador/README.md](roadmap/4.0-borrador/README.md).

Las comprobaciones de las misiones cerradas están en el
[seguimiento](CONTINUATION.md#seguimiento) y no son misiones.

## Después

Ninguno de estos puntos está aprobado como misión.

- Fase 7 de rendimiento: cerrada el 2026-12-17. Quedan dos seguimientos
  opcionales en [fase7-rendimiento.md](roadmap/4.0-borrador/fase7-rendimiento.md):
  medir en vivo el cielo del bloqueo y un helper nativo para sustituir `df` y la
  sonda de temperatura (`Storage` y `Cpu` a cero lanzamientos).
- QML Next Generation: las fases 1 a 3 están hechas y la fase 4 está
  reconciliada por superficie en
  [qml-next-f1-auditoria.md](roadmap/4.0-borrador/qml-next-f1-auditoria.md).
  Constan como hechos Tray 2.0 y Hub Next; el resto (Launcher 2.0, Lockscreen 2.0,
  Notifications 2.0, Widget System 2.0 y Settings Next) se ordena en olas en
  «Orden y paralelismo». Son cambios visuales de riesgo alto que exigen QA en
  vivo y reinstalar; no se empiezan sin tu aprobación.
- Retirar el anclaje del snapshot de Arch cuando se cumpla la condición de
  [TESTING.md](TESTING.md#snapshot-de-arch-linux).

## Fuera de alcance

- Servicios con API externa no autorizados: la lista cerrada de integraciones
  está en [integraciones.md](roadmap/4.0-borrador/integraciones.md) (30
  autorizadas, 45 rechazadas).
- Gaming Center y Cortetsu Updater: retirados del producto. No se instalan, no
  se conectan a `ScreenState`/`Panels`/`ContentWindow`, no exponen IPC ni dejan
  helpers en `~/.local/bin`. La configuración de juegos y las actualizaciones
  del repositorio se hacen a mano fuera del runtime QML.
- Display Manager no edita EDID ni acepta modelines personalizados sin un flujo
  experto aparte.
- Orbital no reproduce fondos Web: el CEF de `linux-wallpaperengine` corre sin
  sandbox ([ORBITAL_MOTORES.md](roadmap/cortetsu-3.0/ORBITAL_MOTORES.md)).
