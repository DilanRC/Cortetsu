# Continuación de Cortetsu 3.0

> Histórico: narrativa de las sesiones del 3 y 4 de diciembre de 2026, antes
> llamada `roadmap/cortetsu-3.0/CONTINUATION.md`. El estado vigente está en
> [docs/CONTINUATION.md](../../CONTINUATION.md).

Documento para retomar sin historial de conversación. Actualizado el 4 de diciembre de 2026 (QA física de Orbital 2.0, Settings 2.0 y notificaciones).

## Estado

| | |
| --- | --- |
| HEAD inicial de la sesión | `9a159ed3` (= `origin/main`) |
| HEAD final | ver `git log -1`; último código en HEAD |
| Generación instalada | sistema `20261204-071331-336563-251401774`, revisión `d3c6c93f` (lo posterior es solo documentación); `cortetsu test` y `verify` PASS |
| Rollback | `cortetsu rollback` (revisión anterior `c426fd02`) |
| Publicación | nada publicado; hace falta autorización expresa de Dilan para `git push` |

## QA física completa (4-12): `DONE_WITH_CONCERNS`

Se hizo en el WS 9 vacío, con puntero virtual (vinput), capturas solo de ese WS y cierre de superficies por IPC, nunca con teclas.

**Verificado físicamente (F):**
- Orbital: ver [../orbital-2.0/ESTADO.md](../orbital-2.0/ESTADO.md).
- Ajustes con puntero: navegación lateral y por filas (Interfaz → Overview) y chips.
- Páginas Overview, Iconos, Ajustes por pantalla (`screens`), Ventanas y Acerca de; el emblema de «Acerca de» se ve.
- Washi y Kurogane con «Probar»; «Volver al guardado» deja `themeId: ink`.
- Separador del menú contextual del Launcher antes de «Desinstalar…».
- Notificaciones: «Descartar» en el aviso y en el centro.

**Hallazgos corregidos con pruebas de regresión:**
- `8e8e34ca`: un ajuste cambiado y devuelto a su valor dentro del retardo de guardado producía el mismo texto. `FileView.setText` no escribe nada en ese caso ni emite `saved`, así que `writing` quedaba en `true` y todo cambio posterior se encolaba para siempre tras «Guardando…» hasta reiniciar el shell. El mismo silencio dejaba cava parado al apagar y encender el visualizador, y una exportación de contexto repetida sin aviso. Nueva prueba: `test-cortetsu-spectrum-runtime.py`; ampliadas las de Ajustes y contextos. Cada una falla sin el arreglo.
- `d3c6c93f`: nada escuchaba `Notification.closed`. «Aceptar» (acción no residente) o un `CloseNotification` de la app dejaban el aviso en pantalla. Se amplió `test-notification-history-runtime.py`, que falla sin el arreglo.

**Instalado:** generación `20261204-071331-336563-251401774`. `cortetsu test`, `install` y `verify` PASS. Shell reiniciado: una `qs`, `NRestarts=0`.

**No verificable aquí:**
- Monitor externo: solo está conectado eDP-1.
- La suscripción dentro del cliente de Steam: es una acción de la cuenta de Dilan.
- GPU/VRAM de Orbital.

## Orbital 2.0, segunda sesión (4-12): `IMPLEMENTED_UNVERIFIED` (superado por la QA física de arriba)

Estado por requisito: [../orbital-2.0/ESTADO.md](../orbital-2.0/ESTADO.md). Rendimiento: [../orbital-2.0/RENDIMIENTO.md](../orbital-2.0/RENDIMIENTO.md).

- `4e7b70f8`: banco `bench-orbital-library.py` y línea base.
- `05626626`: `cortetsu-orbital workshop browse|status`, catálogo público sin cuenta ni clave, caché persistente.
- `a7899294`: Orbital › Descubrir; suscripción delegada en el cliente de Steam y seguimiento en disco; `test-wallpaper-manager.py` corregido y en CI.
- Prueba de red lenta y sin conexión: `test-orbital-workshop-provider.py`.
- Instalado: generación `20261204-063403-290382-817949080` (tras `fix(orbital)` de texto plano), `cortetsu test` y `verify` PASS, shell reiniciado (una `qs`, `NRestarts=0`, journal limpio, sin red al arrancar).
- `86755903`: rediseño de la biblioteca al estilo Wallpaper Engine; renders en los tres temas. Instalado: generación `20261204-064045-301798-561263654`, `cortetsu test` y `verify` PASS, una `qs`, `NRestarts=0`.
- Pendiente (físico): Orbital y Descubrir con puntero en la sesión real, una suscripción de punta a punta en el cliente de Steam, GPU/VRAM. Las capturas offscreen no pintan las miniaturas con máscara redondeada.

## Orbital 2.0, primera sesión (4-12): `PARTIAL`

Estado por requisito: [../orbital-2.0/ESTADO.md](../orbital-2.0/ESTADO.md).

- `835d47fa` + `cfa1b143`: historial de fondos animados en `orbital-history.json`, aparte para que un rollback siga leyendo `orbital.json` (prueba Rust `history_is_most_recent_first_unique_and_bounded`), filtro «Recientes» y orden por biblioteca/título/fecha/tipo.
- `ConnectivityNmAdapter.qml`: `busy` ya no recibe `undefined`; era lo que tumbaba `cortetsu test` en la observación de Wi-Fi.
- Instalado: generación `20261204-061107-248065-608495444` (revisión `cfa1b143`), `cortetsu verify` PASS, `cortetsu-shell` reiniciado (una `qs`, `NRestarts=0`, journal limpio).
- Fuera de gates y ya rojo antes: `test-wallpaper-manager.py` (espera `onWallpaperApplyFailed` con otra firma).
- Siguiente: decidir la vía del Workshop online (clave de Steam Web API) y luego descargas con progreso, medición base, caché de miniaturas y rediseño.

## Cierre de Settings 2.0 (4-12): `DONE_WITH_CONCERNS`

- **Desarrollo terminado.** Los cinco commits de la entrega (`14626459`, `6bc8a5c2`, `0aabc8b9`, `f880c81b`, `1be40b2c`) están en `main` y ya coinciden con `origin/main` (0 por delante al empezar el 4-12). Los cambios de `.codebase-memory/` del árbol son ajenos y se conservan sin commitear.
- **Prueba de arranque reforzada.** `scripts/features/test-qml-icon-image-thread.py` (en CI) recorre todo el QML del shell y falla si una `Image` asíncrona puede cargar `image://icon`. Al escribirla encontró tres casos más de la misma carrera de KIconLoader, ya corregidos: favoritos del Launcher, notificaciones perdidas del Lock y filas de apps en Teclados. Comprobado en rojo sin la corrección y en verde con ella.
- **Pendiente físico (no bloquea el desarrollo).** Uso con puntero de las páginas nuevas en la sesión real, aspecto en Washi y Kurogane fuera del arnés, y monitor externo real: solo hay eDP-1; la reconexión en otro puerto solo se probó con pantallas simuladas.
- No se repitió la certificación completa de Settings.

## Settings 2.0, entrega final (cuarta sesión del 3-12)

Matriz reescrita con criterio de seis ejes: [MATRIZ_COMPARATIVA.md](../settings-2.0/MATRIZ_COMPARATIVA.md). Capa por pantalla: [ADR-010](../../architecture/adr-010-per-screen-preferences.md). Detalle de uso y pruebas: [SETTINGS.md](../../SETTINGS.md#entrega-final-de-settings-20).

| Cambio | Commit | Estado |
| --- | --- | --- |
| Volver al valor predeterminado por ajuste (≈90 filas; predeterminado capturado antes de leer `preferences.json`) | `14626459` | I P In |
| Interfaz › Overview: columnas, tamaño y separación de tarjetas, alcance, orden, vista previa (captura, en vivo, icono), realce | `14626459` | I P In; Hyprland anidado F |
| Personalización › Iconos: temas XDG con muestra, GTK (GSettings) y qtengine, vuelta al sistema con respaldo | `14626459` | I P In; lado nativo F en la sesión real |
| Sistema › Ajustes por pantalla: excepciones con herencia, clave por modelo y serie, desconectadas recordadas | `14626459` | I P In; Hyprland anidado F |
| Perfil visual con `iconTheme`, `overview`, `screens`; perfiles antiguos compatibles | `14626459` | I P In |
| `overview inspect` por IPC y prueba anidada `test-settings20-nested.py` | HEAD | I P In |
| Pruebas desfasadas `test-cortetsu-native-popups.py` y `test-status-pill.sh` al contrato actual | `14626459` | P |

Pruebas: runtime de Ajustes completo (incluye `perSetting` 29 PASS, con clic real sobre el reinicio y `perSettingRestore`; 229 páginas), `test-cortetsu-settings.py`, `test-cortetsu-screen-prefs.py` (13 PASS, en CI), `test-cortetsu-window-style.py`, `desktop-runtime-rs` (icon_theme 2/2, theme_sync 11/11), `platform-rs`, pruebas del Overview, render de las 114 páginas en Ink, Washi y Kurogane (revisadas Iconos, Overview y Por pantalla), `cortetsu test` PASS, `cortetsu install` + `verify` PASS.

**Verificación física.** Tema de iconos en la sesión real: `cortetsu-scheme icons apply breeze` cambió GSettings y qtengine; `restore` devolvió Papirus-Dark y `qtengine/config.json` idéntico byte a byte (hash `db699553…`). Overview y excepciones por pantalla en Hyprland anidado (WS 4): con `scope=workspace` como excepción de la pantalla, 2 tarjetas (escritorio activo); quitada la excepción, hereda el general `all` y muestra 3; tarjetas grandes y vista previa de icono aplicadas; sin avisos QML.

**Memoria y CPU** (una `qs`, reposo, mediana de 12 muestras de `VmRSS` y CPU en 60 s, ~9 min tras arrancar): antes (`c426fd02`, 10 min) 555 MiB y 0,38 % de un núcleo; después (HEAD, 8 min) 511 MiB y 0,40 %. Sin regresión: la diferencia de RSS está dentro de la variación entre arranques (541–591 MiB en sesiones anteriores) y la CPU es igual. Las páginas nuevas solo se crean al abrirlas; `IconThemes` lista una vez al arrancar (un proceso de 30–50 ms); el Overview no captura nada con vista previa «icono» y con «en vivo» cuesta una captura por tarjeta y fotograma, como avisa la fila. Journal sin avisos tras el reinicio.

**Crash al arrancar corregido.** Tras instalar, el shell cayó con SIGSEGV en `KIconLoader::loadScaledIcon` en 6 de unos 8 arranques (ya había uno el 2-12, antes de esta entrega). Causa: `CortetsuWorkspaceDots.qml` cargaba `image://icon` de forma asíncrona, así que el hilo lector de imágenes usaba KIconLoader (qtengine, no apto para hilos) a la vez que el principal. Pasa a carga síncrona, como el resto de iconos del shell, y entra en la lista de `test-cortetsu-native-popups.py`. Después: 3 reinicios seguidos sin crash, `NRestarts=0`, una `qs`.

**Revisión externa.** `ai-review normal`: un P3 válido (al arrancar solo se comparaba GTK con el tema de iconos guardado; Qt podía quedar desincronizado), corregido. AGY no corrió (diff demasiado largo para sus argumentos).

**Limitaciones de verificación, no de desarrollo.** Dilan estaba usando el equipo (el cursor y el WS activo cambiaron), así que no se abrieron Ajustes ni el Overview sobre su escritorio ni se inyectaron clics: el uso con puntero de las páginas nuevas en la sesión real y su aspecto en Washi y Kurogane fuera del arnés quedan sin verificar físicamente. Solo hay una pantalla conectada (eDP-1, modelo `0x0CFD`, sin serie): reconectar un monitor externo en otro puerto se probó con pantallas simuladas, no con hardware. `grim` no captura el anidado en un WS silencioso. `cortetsu test` imprime «no se pudo aplicar la regla de animación de paneles retenidos en live (Lua error)» desde `cortetsu-realm`; no depende de esta entrega (no se tocó `rules.lua`) y el gate sale 0.

## Settings 2.0 (tercera sesión del 3-12)

Matriz frente a end-4, Caelestia y Nebula: [../settings-2.0/MATRIZ_COMPARATIVA.md](../settings-2.0/MATRIZ_COMPARATIVA.md). Decisión de arquitectura: [ADR-009](../../architecture/adr-009-hyprland-reads-shell-preferences.md).

| Cambio | Commit | Estado |
| --- | --- | --- |
| Personalización › Ventanas (separación, borde, esquinas, opacidad, desenfoque, sombra, animaciones; reinicio con confirmación) | `12d221ab` | I P In; lado Hyprland F |
| Duración de las animaciones ×0,5–×2 (shell y Hyprland); «Reducir movimiento» apaga también las de ventanas | `12d221ab` | I P In; lado Hyprland F |
| Perfil visual con ventanas y animación; «Deshacer la última importación» (`cortetsu-scheme profile restore-last`) | `12d221ab` | I P In |
| Micrófono del Hub pasado por las vistas (contrato de vista roto desde `a2db3b27`) | `cdfb0a42` | I P In |
| Gates desfasados: doble de audio sin micrófono, doble de Orbital sin `retainLibrary`/`releaseLibrary`, fixtures sin `WindowStyle.js` | `12d221ab`, `c426fd02` | P |

Pruebas: `test-cortetsu-window-style.py` (24 PASS, en CI), runtime de Ajustes con escenarios `windowStyle`/`windowStyleRestore` (PASS), `theme_sync.rs` 10/10, `tst_MotionTokens` 10/10, `build-regressions.sh` sobre la generación de scratch PASS, `cortetsu test` PASS.

Verificación en la sesión real (eDP-1): con `preferences.json` editado temporalmente, `hyprctl reload config-only` dio `gaps_in 12`, `rounding 4`, `blur:passes 3` y `windowsIn` de 5 a 7,5; `configerrors` vacío. Se restauró el archivo byte a byte (hash igual) y volvieron `rounding 15` y velocidad 5. Tras `systemctl --user restart cortetsu-shell`: una `qs`, sin zombis, Orbital restaurado con `replay`, RSS 541 MiB, journal sin avisos QML nuevos.

No verificado físicamente: mover los controles de la página Ventanas con el puntero en la sesión real (cubierto en el arnés: UI → preferencia → `hyprctl reload config-only` → proceso nuevo) y el aspecto de la página en Washi y Kurogane.

Pruebas fuera de los gates que siguen desfasadas: `test-cortetsu-native-popups.py` (`text: root.hasBattery`, falla igual en `b8ef6920`), `cortetsu/tests/test-status-pill.sh`.

## Sesiones anteriores del 3-12

### Primera sesión del 3-12

- Revisado el estado: entre `e5541bfc` (instalado) y `374e1502` solo había documentación, así que no hubo regresiones de código que corregir.
- Fase 1: el separador del menú del Launcher pasa a `CortetsuDivider` (`e77bc94a`). Se instaló. `test-qml-design-lint.py`, `test-cortetsu-launcher.py` y `test-cortetsu-launcher-host.py` pasan. La recarga suave no dejó avisos QML y sigue habiendo un solo `qs`.
- Orbital: la recarga suave terminó el supervisor, como está documentado. `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false` lo restauró.
- Registro: se corrigieron dos pendientes desfasados (galería y exploración del Launcher ya existían).

- Fase 2, repaso ADR-008 de Ajustes (`25968c27`). «Acerca de» pasa a `CortetsuHero` con texto `colorOnSurface`. El aviso de error de Wi-Fi ajusta su altura al contenido y muestra hasta 4 líneas. Gate de Ajustes PASS y captura de «Acerca de» revisada. Instalado.
- Sesión real: tras dos recargas suaves en el mismo proceso aparecieron 36 avisos `Regions.qml: Cannot find member data` (inline component `R`). Con `systemctl --user restart cortetsu-shell` desaparecen. Después del reinicio hay un `qs`, ningún zombi y Orbital restaurado con `replay`. Los dos avisos de hilo de QObject al arrancar ya salían desde el 27-11.

No verificado físicamente: el emblema de «Acerca de», que el arnés no pinta (ni antes ni después del cambio), y el aspecto del separador nuevo en el menú contextual. Hacerlo exige abrir el menú con el puntero en la sesión real.

### Segunda sesión del 3-12

Estados: I = implementado, P = probado, In = instalado, F = verificado físicamente en eDP-1.

| Cambio | Commit | Estado |
| --- | --- | --- |
| Inline component `R` de `drawers/Regions.qml` pasa a `RegionCutout.qml` | `1adbf517` | I P In F |
| Tema de iconos inicializado en el hilo principal (`shell.qml`) | `702d1119` | I P In F |
| Indicador MIC en la `StatusPill`, mezclador sin streams de captura | `a2db3b27` | I P In F |
| Fase 2: emblema de «Acerca de» en Ink, Washi y Kurogane | — | F |
| Fase 2: separador del menú del Launcher en Ink y Kurogane | — | F; Washi sin verificar |

**Avisos de `Regions.qml`.** Reproducido en el `qs` real, sin instalar nada: aparecen desde la 3.ª `Quickshell.reload(false)` seguida. Una instancia aislada mínima, con el mismo patrón y cambiando el symlink de generación, no lo reprodujo en 5 recargas. Los avisos salen después de `Configuration Loaded`: es el motor nuevo el que evalúa los objetos del inline component, y su caché de propiedades queda obsoleta entre motores. Es el mismo fallo de Qt que `Lean`/`Glide` (ver `docs/` de la fase 4). Corrección: el componente pasa a un archivo propio. Tras el arreglo: 6 recargas seguidas, 0 avisos, un `qs`, RSS estable (576–591 MB).

**Avisos de hilo de `QObject` (desde el 27-11).** El plugin de tema de plataforma `qtengine` (`libqt6engine-plugin.so`, `QT_QPA_PLATFORMTHEME=qtengine`) se inicializa la primera vez que se busca un icono. La primera búsqueda era un `image://icon` asíncrono, así que ocurría en el hilo `QQuickPixmapReader`. En una instancia aislada salen 2 avisos y ninguno sin `qtengine` o sin iconos. Una llamada a `Quickshell.iconPath()` en la raíz los elimina. Tras instalar: arranque y 5 recargas sin avisos.

**Avisos de `Time.qml` y `CortetsuHypr.qml` («Unable to assign [undefined]»).** Salen unos 300 ms después de cargar, al destruirse el motor saliente, y no en todas las recargas. Son bindings del motor viejo, no afectan al nuevo y no se cambiaron.

**Micrófono.** Comprobado en Quickshell 0.3.2 con `pw-record` contra nodos reales: un stream de captura informa `isSink=false`, igual que uno de reproducción. Por eso se separan por `media.class` (`Stream/Input/Audio`). Una captura del monitor de un sink lleva `stream.capture.sink=true` y no cuenta como uso del micrófono. Evidencia física: `~/.local/state/cortetsu/qa-fisica-20261203/mic-secuencia.png`, con micrófono Ryzen HD Audio y volumen restaurado a 1.00.

**QA física.** Se hizo en el WS 4 vacío, con `scheme.json` y `preferences.json` restaurados byte a byte (hashes `9cb28ff9…` y `87294061…`). La prueba de Washi del menú se interrumpió porque Dilan volvió a su WS: la captura con ventanas personales se borró y se detuvo `ydotoold`. Al cambiar de tema, `themeProfiles` se reescribe y hay que restaurarlo.

Tests de texto desfasados antes de esta sesión, fuera de los gates: `test-contentwindow-focusgrab-parity.py`, `test-osd-host.py` y `cortetsu/tests/test-status-pill.sh`.

## Pendientes reales

1. Separador del menú del Launcher en Washi, con Dilan ausente o en el arnés. Clic derecho real con `ydotool`, socket `/run/user/1000/.ydotool_socket`.
2. Wi-Fi: el cambio entre dos redes guardadas sigue sin probarse en vivo, porque solo hay un perfil y la otra red pide contraseña. Desconexión y reconexión **verificadas físicamente el 3-12** con autorización de Dilan, con un rescate programado `systemd-run --on-active=30` que se canceló después. NetworkManager pasó a `connected (local only)` y el icono del Hub a Wi-Fi tachado. Tras `nmcli con up` volvió a `connected` y al icono activo; ping correcto. Evidencia: `qa-fisica-20261203/wifi-secuencia.png`.
3. Micrófono conectado en caliente (USB o Bluetooth): no hay equipo.
4. Fases 5 y 7 físicas: latencia del primer fotograma del OSD, HDMI, privacidad y consumo del bloqueo.
5. Escalado mixto: fuera por decisión de Dilan.

## Próxima tarea exacta

QA con puntero de Ajustes › Overview, Iconos y Por pantalla en Ink, Washi y Kurogane con Dilan ausente; reconectar un monitor externo en otro puerto y comprobar que conserva sus excepciones. Después, ampliar la capa por pantalla (OSD, avisos, transparencia) y migrar a ella los mapas del Hub por conector.

Anterior:

Settings 2.0, siguiente ronda (pendientes de la matriz): capa general por monitor como la de Caelestia, página de Overview, selector de tema de iconos GTK y reinicio por control. Antes, QA física de la página Ventanas en los tres temas con Dilan ausente o en el arnés.

## Decisiones vigentes

- Thermos en línea y en secuencia, sin subagentes.
- Pruebas que matan procesos se hacen en un compositor anidado (`nested-regressions.py`, primer WS libre de eDP-1). No inyectar teclas en la sesión real.
- `cortetsu install` solo compila y verifica. Los atajos nuevos requieren `hyprctl reload`, y un componente QML nuevo, reiniciar `cortetsu-shell`.
- El aspecto de las ventanas vive en `preferences.json` y lo lee `hyprland.lua` (ADR-009); no volver a `hl.config` en vivo desde la shell.
- Un ajuste por pantalla se lee con `CortetsuConfig.forScreen`; la ruta debe estar en `ScreenPrefs.SCOPED` y en `SCREEN_PATHS` (Rust) a la vez (ADR-010).
- El predeterminado de cada ajuste es `CortetsuConfig.defaultOf(ruta)`; no crear tablas de valores por defecto paralelas.
- Tras más de una recarga suave, reiniciar `cortetsu-shell` antes de leer avisos del journal. Después, `qs ipc --pid $(pgrep -x qs) call orbital replay eDP-1 false`.
