# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente

El [Centro de Integraciones](INTEGRATIONS_CENTER.md) está instalado; lo que
depende de Dilan está en el [seguimiento](CONTINUATION.md#seguimiento).
[Centro 2.0](roadmap/centro-2.0/README.md) y [Cortetsu 5.0](roadmap/5.0-borrador/README.md)
se instalaron completas el 2026-12-25. Cortetsu 4.0 (F0 a F5) está cerrada por decisión de Dilan
el 2026-12-20; el estado por fase y la matriz de 1272 propuestas están en
[roadmap/4.0-borrador/README.md](roadmap/4.0-borrador/README.md).

[Temas 2.0](roadmap/temas-2.0/README.md) (doce temas nuevos, tres materiales e
iconos con relleno, peso y tamaño óptico) se instaló el 2026-12-25.

Abierta el mismo día: [Cortetsu 6.0](roadmap/6.0-borrador/README.md), por olas.

[Cortetsu 7.0](roadmap/7.0/README.md) se instaló completa el 2026-12-31. Lo que dejó sin
adoptar está en [LABORATORIOS.md](roadmap/7.0/LABORATORIOS.md).

[Cortetsu 7.1](roadmap/7.1/README.md) está terminada en la rama local `cortetsu-7.1`, sin
publicar ni instalar. Lo siguiente es que Dilan decida: publicarla, pasar la CI e instalar.

Las comprobaciones de las misiones cerradas están en el
[seguimiento](CONTINUATION.md#seguimiento) y no son misiones.

## Después

Ninguno de estos puntos está aprobado como misión.

- Fase 7 de rendimiento y QML Next (fases 1 a 4): cerradas, también sus
  seguimientos. Detalle en
  [fase7-rendimiento.md](roadmap/4.0-borrador/fase7-rendimiento.md) y
  [qml-next-f1-auditoria.md](roadmap/4.0-borrador/qml-next-f1-auditoria.md).
- Retirar el anclaje del snapshot de Arch cuando se cumpla la condición de
  [TESTING.md](TESTING.md#snapshot-de-arch-linux).

## Fuera de alcance

- Biblioteca de juegos en el lanzador (`GL-01` a `GL-03`): descartada el
  2026-12-20. Steam crea una entrada de escritorio por juego y el proveedor de
  aplicaciones ya las encuentra; los 7 títulos instalados salen así. Un segundo
  buscador los duplicaría. Revisar si se usa una tienda que no cree entradas.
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
