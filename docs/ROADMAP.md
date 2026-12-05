# Hoja de ruta

Qué viene y qué queda fuera. El estado de cada misión cerrada está en
[CONTINUATION.md](CONTINUATION.md); los planes cerrados, en [history/](history/).

## Siguiente

**Selector de archivos propio (portal FileChooser).** Es la última ventana
ajena de uso diario que nombra [PRODUCT.md](../PRODUCT.md): «Abrir» y «Guardar
como» de Firefox, Steam, Electron y Flatpak abren hoy el diálogo de
`xdg-desktop-portal-gtk` (`hyprland-portals.conf`: `default=hyprland;gtk`).
Alcance: un backend `org.freedesktop.impl.portal.FileChooser` (`OpenFile`,
`SaveFile`, `SaveFiles`) en `desktop-runtime-rs` y una superficie QML con
teclado primero, filtros, selección múltiple, nombre y carpeta al guardar,
confirmación de sobrescritura, lugares, recientes y vista previa. El enrutado
se hace con configuración de usuario; quitarla devuelve el portal GTK.
Criterios: Firefox, una app Flatpak y `gdbus` abren y guardan por Cortetsu;
cancelar devuelve el código de respuesta correcto; ninguna ruta va a logs ni a
IPC en claro; dos monitores y escala 1,5; pruebas de contrato D-Bus y prueba
aislada; reversible por generaciones.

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
