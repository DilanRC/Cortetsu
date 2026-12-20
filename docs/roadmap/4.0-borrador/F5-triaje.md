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
| 7 | Reloj mundial | No existe | `CortetsuRegional.js` |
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
| T-1 … W-2 | Pendientes |
