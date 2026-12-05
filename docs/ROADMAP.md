# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente

Sin misión abierta. El selector de archivos propio está instalado y activo
([FILE_CHOOSER.md](FILE_CHOOSER.md)).

Las comprobaciones de las misiones cerradas están en el
[seguimiento](CONTINUATION.md#seguimiento) y no son misiones.

## Después

- Retirar el anclaje del snapshot de Arch cuando se cumpla la condición de
  [TESTING.md](TESTING.md#snapshot-de-arch-linux).

## Fuera de alcance

- Escalado mixto y umbrales de energía, por decisión de Dilan.
- Gaming Center y Cortetsu Updater: retirados del producto. No se instalan, no
  se conectan a `ScreenState`/`Panels`/`ContentWindow`, no exponen IPC ni dejan
  helpers en `~/.local/bin`. La configuración de juegos y las actualizaciones
  del repositorio se hacen a mano fuera del runtime QML.
- Display Manager no edita EDID ni acepta modelines personalizados sin un flujo
  experto aparte.
- Orbital no reproduce fondos Web: el CEF de `linux-wallpaperengine` corre sin
  sandbox ([ORBITAL_MOTORES.md](roadmap/cortetsu-3.0/ORBITAL_MOTORES.md)).
