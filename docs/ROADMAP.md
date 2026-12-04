# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente: Hub 2.0 (en curso)

Especificación y estado por criterio en
[hub-2.0/ESPECIFICACION.md](roadmap/hub-2.0/ESPECIFICACION.md). Hecho: posición
por pantalla (ADR-010) con migración. Falta: rediseño visual Premium Sobria,
auditoría de popouts y bandeja, medición de rendimiento.

## Después

- Ampliar la capa por pantalla (ADR-010) a OSD, avisos y transparencia.
- Escala tipográfica por rol en Ajustes.
- Actualizar o borrar las comprobaciones archivadas como `pendiente`
  ([TESTING.md](TESTING.md#registro-de-comprobaciones)).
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
