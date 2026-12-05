# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente

**Orbital 2.2: un renderer para todas las pantallas.** Hoy Orbital lanza un
proceso de `linux-wallpaperengine` por monitor: con el mismo vídeo en eDP-1 y
HDMI-A-1 son dos procesos de ~400 MiB RSS y ~14 % CPU cada uno
([medición](roadmap/orbital-2.0/RENDIMIENTO.md#orbital-21-gpu-vram-y-energía)).
El motor ya acepta varios pares `--screen-root`/`--bg` en un mismo proceso.
Objetivo: un proceso por sesión (o por política de GPU) que sirva a todas las
pantallas, con la cubierta estática y la pausa por monitor intactas.
Criterios: memoria y CPU totales con dos monitores medidas antes y después con
`bench-orbital-renderer.py`; cambiar el fondo de un monitor no corta el del
otro, o la cubierta lo oculta sin hueco; pausa por bloqueo, batería, contexto
y DPMS por monitor; audio en un solo monitor; prueba anidada y unitaria.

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
