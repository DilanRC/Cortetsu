# Quién escribe y quién confirma cada ajuste

De cada ajuste, desde el clic hasta la relectura. Si vas a añadir un control, pasa por el
dueño de la segunda columna: un segundo escritor necesita antes un árbitro.

| Dominio | Quién escribe | Quién lo pide | Árbitro | Cómo se confirma |
| --- | --- | --- | --- | --- |
| Perfil de energía | `power-profiles-daemon` | `CortetsuPower.setProfile` (Hub, contextos), `cortetsu-hardware-power set-profile` (Hardware) y `cortetsu-power-auto` | La orden manual gana: `cortetsu-power-auto` se retira si `automation_override` está puesto. Un contexto no toca lo que lleva el coordinador (`ownedByAutomation`) | Propiedad D-Bus `PowerProfiles.profile`; la página de Hardware relee cada 2,5 s mientras se ve |
| No molestar | `cortetsu-notifications` (Rust), en `notification-status.json` | `Notifs.setDnd` y `toggleDnd`; atajo, Hub, Centro, Ajustes, contextos y coordinador | El propio ayudante, con bloqueo y revisión; una acción del usuario pone `override` y el coordinador la respeta | El shell vigila el archivo y `Notifs.dnd` cambia al releerlo, no al pedirlo |
| Modo juego | `cortetsu-gamemode` (Rust), sobre opciones de Hyprland | `GameMode.setEnabled`; Hub, OSD, tablero, contextos y coordinador | Una cola en `GameMode.qml` (solo cuenta el último deseo) y un bloqueo en el ayudante | El ayudante relee las opciones en Hyprland; `changed` nombra las que no coinciden |
| Fondo fijo | `cortetsu-wallpaper-select` | `CortetsuWallpapers.apply`; biblioteca, launcher, rotación y clima | `applying` admite una a la vez; rotación y clima ceden ante un cambio en curso | El archivo de estado del fondo, vigilado; la vista previa no lo cambia |
| Fondo animado | `cortetsu-orbital`, en `orbital.json` | `Orbital.apply`; biblioteca, perfiles y contextos | Un supervisor por sesión, con número de operación | Estado del supervisor por monitor |
| Disposición de widgets y Hub | `CortetsuConfig`, en `preferences.json` | `DesktopWidgets` (widgets), Ajustes y escenas | Un solo escritor con escritura atómica; `cortetsu config` avisa por IPC y el shell relee | `saveState` pasa a `saved` cuando el archivo se ha escrito y releído |
| Historial del portapapeles | `cortetsu-privacy` (Rust) y el `clipse` que él lanza, en `~/.config/clipse` | El panel y Ajustes, por `ClipboardGuard`; cada copia, por `store` | Un turno (`history.lock`) que nadie se salta; sin turno en 5 s la copia se rechaza | La respuesta del ayudante, validada entera; lo que no se guardó, en `clipboard-store.json` |
| Escenas | `DesktopScenes`, en `scenes.json` | Ajustes, editor, contextos y reglas | `GuardedFile`: solo escribe si el disco dice lo que se leyó | Se relee y se compara antes de anunciarla |
| Escena a medias | `DesktopScenes`, en `scene-step.json` | El propio servicio, al aplicar o deshacer | `settleCut` decide con lo que dicen los dos archivos; no recuerda el corte anterior | Se borra al quedar releídos el escritorio y la biblioteca; mientras tanto, «Ver operación pendiente» |
| Copia de lo que otra versión borra | `CortetsuConfig`, en su copia privada | Cada guardado de preferencias | Lleva huella de equipo y usuario: una ajena no se mezcla | Aparte de las preferencias: Ajustes dice los dos resultados |
| Grabación | `cortetsu-record` (Rust) | `CortetsuRecorder`; Hub, atajo y repetición | La orden de parar lleva proceso e inicio de la grabación mostrada | El grabador escribe el archivo y el ayudante lo anuncia una vez |
| Reglas | `CortetsuRules`, en `rules.json` | Ajustes | `GuardedFile`, igual; apagar una no espera al disco | Solo actúa lo que ya se releyó (`confirmed`) |
| Resolución y escala | `cortetsu-hardware-display`, en `hypr-user.lua` | `DisplayTransaction` | Vista previa con cuenta atrás: sin confirmar, vuelve sola | Se releen las salidas de Hyprland antes de guardar |

Un acuse del transporte no es una lectura. Mientras no hay relectura, la interfaz dice
«solicitado» o «enviado» ([ADR-012](adr-012-reading-contract.md)).
