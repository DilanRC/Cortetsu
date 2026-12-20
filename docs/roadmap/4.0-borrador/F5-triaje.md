# F5 · Triaje y adopción (2026-12-19)

Dilan eligió cuatro grupos de las 283 filas `OPCIONAL_F5` con `CANDIDATA_OWNER`: Launcher local, Tiempo, Hardware Center y Fondo y escritorio. Quedan fuera las que piden API externa, otro compositor u hardware ausente. Antes de proponer incrementos se comprobó en fuente qué existe ya (lectura estática, sin ejecutar).

## Brecha medida

| # | Capacidad | Estado | Owner |
|---|---|---|---|
| 1 | Calculadora del launcher | Parcial: `qalc` y copiar existen; falta historial | `modules/launcher/services/Calc.qml` |
| 2 | Emoji y símbolos | Existe (`Emojis.qml`, `data/emojis.txt`); sin búsqueda por code point | sin incremento |
| 3 | Transformar texto | No existe | `LauncherProviders.js` |
| 4 | Proyectos recientes de VS Code y JetBrains | No existe | servicio nuevo junto a `services/Files.qml` |
| 5 | Temporizador libre HHMMSS | Parcial: Pomodoro solo en minutos | `desktop-runtime-rs/src/pomodoro.rs` |
| 6 | Alarma por días con posponer | No existe | módulo nuevo en `desktop-runtime-rs` |
| 7 | Reloj mundial | No existía; ahora tarjeta del Calendario | `desktop-runtime-rs/src/worldclock.rs`, `modules/worldclock/` |
| 8 | Volúmenes extraíbles | Parcial: discos solo para E/S | `hardware.rs`, `IOPage.qml` |
| 9 | Salud de discos | No existe | `hardware.rs`, `Health.js` |
| 10 | Puertos en escucha | No existe | `hardware.rs`, `IOPage.qml` |
| 11 | Servicios systemd fallidos | No existe | `hardware.rs`, `Health.js` |
| 12 | Atenuar el fondo | No existe | `modules/background/Wallpaper.qml` |
| 13 | Rotación de fondos | Parcial: aleatorio manual | `WallpaperController.qml` |
| 14 | Reloj sobre el fondo | Existe (`ClockWidget.qml`) | sin incremento |

## Incrementos

Orden y un commit por incremento; cada uno con prueba propia, control rojo y reversión por `git revert`.

- **L-1** Launcher: historial de la calculadora y modo de transformación de texto.
- **L-2** Launcher: proveedor de proyectos recientes (lee solo archivos locales de VS Code y JetBrains).
- **T-1** Temporizador libre con entrada HHMMSS sobre el motor de Pomodoro.
- **T-2** Alarmas a una hora con días de repetición y posponer.
- **T-3** Reloj mundial con zonas elegidas.
- **H-1** Volúmenes extraíbles en Hardware Center (listar, montar, desmontar sin root vía udisks).
- **H-2** Salud de discos y servicios systemd fallidos en el banner de salud.
- **H-3** Puertos en escucha.
- **W-1** Atenuación del fondo con control rápido.
- **W-2** Rotación automática de fondos por intervalo.

## Estado

| Inc. | Estado |
|---|---|
| L-1 | Hecho (`98d8b68c`): historial de 20 cuentas en `>calc ` vacío y modo `>caso`; Thermos corregido (errores de qalc no se guardan, escritura atómica, límite de 8 KB). Instalado; layoutAudit 0. Teclado solo en el arnés. |
| L-2 | Hecho (`15ea91e9`): `>proy` lista recientes de VS Code (state.vscdb y storage.json) y JetBrains, solo con editor en PATH y ruta existente; cuelga del interruptor «Archivos y proyectos». Thermos corregido (timeout de sqlite3, tope por fuente, symlinks, XDG_CONFIG_HOME, Code - OSS). Instalado; sin probar abrir un IDE con Intro. |
| T-1 | Hecho (`79c0327a`): fase `TIMER` en `pomodoro.rs` (1 s–24 h; `5m`, `1h30m`, `1:30`, `130`), campo en la tarjeta del Calendario y «Cancelar» en el Dashboard; se rechaza con un pomodoro en curso. Thermos corregido. Instalado; CLI comprobada en vivo; interfaz solo en el arnés. Sin `>timer` en el launcher. Fallo previo ajeno: `test-calendar-pomodoro-services.py` da `ReferenceError: CortetsuConfig` en `CalendarService.qml` (también en `9b114cc8`). |
| T-2 | Hecho (`b6e498e3` y arreglo de install): demonio `cortetsu-alarm` (días, verano, suspensión con 10 min de gracia, posponer), aviso D-Bus crítico con Posponer/Descartar y tarjeta en el Calendario. Thermos independiente corregido (ticks acumulados también en Pomodoro, apagado largo, reintento de aviso, perdedor del lock, hueco de verano). Instalar falló al principio: los módulos estaban en `runtime-required.json` y `verify` valida la generación anterior; se quitaron. En vivo: sonó a la hora (21:32:01, aviso aceptado), posponer 1 min volvió a sonar, descartar y borrar limpios; demonio 10 MiB y 0 % CPU. Sin probar: los botones de la tarjeta real, suspensión y cambio de hora reales. Sin sonido (Cortetsu no tiene). Fallos previos ajenos: `test-calendar-polish.py`, `test-cortetsu-dashboard.py`, orden de Tab del teclado del Calendario. |
| T-3 | Hecho (`7b7e8120`): helper `cortetsu-worldclock` (lee los TZif del sistema, sin dependencias nuevas) y tercera tarjeta en el hueco del Calendario con buscador sin red, diferencia, día relativo y comparador; zonas en `preferences.json` (máx. 12). Thermos corregido (foco por minuto, Intro con consulta vieja, duplicados, `posix/` y `right/`, rangos, todas las zonas del sistema parsean). Instalado; helper comprobado en vivo (Kolkata +11 h 30 y día siguiente; `../../etc/passwd` rechazado). Tarjeta solo en el arnés. |
| H-1 | Hecho (`f2dee3ef`): panel «Unidades extraíbles» en E/S (`volumes.rs` sobre `lsblk`, acciones con `udisksctl` revalidadas), expulsión con confirmación, cierre de LUKS, rechazo si otra ranura del lector está montada; `udevadm monitor` solo con la página visible. Thermos corregido (montajes del sistema por prefijo, LVM/RAID fuera, identidad antes de apagar, repetición de tecla). Instalado; en vivo la sonda lista 0 volúmenes sin USB (el NVMe interno queda fuera). Sin probar con un USB real. |
| H-2 | Hecho (`d2182f72`): sonda `--health` (UDisks2 por `busctl` sin root, hwmon, `systemctl --failed` de sistema y usuario) y avisos en el banner del Resumen, con lista de servicios para copiar el nombre o abrir `journalctl`. Thermos corregido (lectura parcial ya no dice «Todo en orden», SMART antiguo, contadores que avisan solo si suben, plazo de 20 s, NVMe sin serie, altura del banner). Instalado; en vivo: Samsung NVMe ok, 2 % de desgaste, 0 errores, 44,9 °C, SMART recién leído; `ydotool.service` de usuario fallido. Clic, terminal y portapapeles solo en el arnés. |
| H-3 | Hecho (`78cf60e5`): sonda `--ports` sobre `/proc/net` (dueños solo del uid propio, ajenos como Sistema u Otro usuario), panel en E/S que copia `dirección:puerto` y salta a Procesos comprobando `start_ticks`; refresco de 5 s solo con la página visible. Thermos corregido (alturas: Volúmenes vuelve a la columna derecha y comparte el alto con Puertos, sin scroll a 1080 px con 4 discos; búsqueda de dueños con salida anticipada, ~17 ms). Arregla también un TypeError de H-2 en `Health.unchecked` y actualiza `test-cortetsu-hardware-home-runtime.py`. Instalado; en vivo 33 puertos; Hardware abierto por IPC en Resumen y E/S sin errores en el journal. Sin QA visual en sesión real. |
| W-1 | Hecho (`59b5681c`, `5d584ffa`): `wallpaperDim` 0 a 80 % con capa negra por salida en la ventana del fondo (cubre también Orbital, no el bloqueo ni otras superficies); sin capa a 0 % (`WallpaperDimLayer` la descarga por temporizador, no por `item.opacity`: eso daba un bucle de enlaces), fundido con `motionStandardMs`. Control: deslizador de Ajustes, `ipc call cortetsu-wallpaper dim N` y acción «Atenuar el fondo». Probado en arnés; sin QA visual en sesión real. |
| W-2 | Hecho (`200639eb`): `wallpaperRotation` (apagada, 15 min, 30 min, 1 h, 3 h, diaria), aleatorio sin repetir hasta agotar la carpeta (sin `clima/`), estado en `rotation.json`, aplica por `CortetsuWallpapers.apply` (la paleta sigue «Esquema según el fondo»). Espera con bloqueo, modo juego, pantalla completa, Orbital activo, clima activo o aplicación en curso. Los favoritos de Orbital no se rotan (son proyectos animados). Probado en arnés con doble del aplicador; sin instalar ni probar en la sesión real. |
