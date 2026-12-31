# Cortetsu Settings

Settings is a sidebar of categories with the open category's pages listed
under it (category › page › controls), draws its controls with the density and vocabulary of **end-4
Settings** (sections with an icon, segmented choices, compact switches,
sliders with their value), and wears **Cortetsu's identity**: the same pages
look like ink, paper or steel depending on the theme.

end-4 (`end-4/dots-hyprland`, GPL-3.0) is a visual reference only. No QML is
copied; every control is Cortetsu's own and uses the existing services. The
earlier per-control mapping is kept in
[settings-end4-parity.json](settings-end4-parity.json).

Opened with `Super+I`. A normal desktop window (`FloatingWindow`), one per
screen, so it can be moved, tiled and resized like any other.

## What it answers

1. Where am I? The sidebar marks the page under its category; the header
   writes the path, "Apariencia › Temas y colores".
2. Where is a setting? The search at the top of the sidebar lists each
   matching setting with its place; opening one goes to the page, scrolls to
   the control, focuses it and marks it for a moment. The words of a query
   match in any order, across the setting and its page ("hub posición").
3. What does this page control, and what is its value now? Each row.
4. Did my change take effect? The control itself, the row status, the save
   indicator.
5. What needs attention? A vermillion dot on the category, and the reason in
   the page header and on the page's row in the sidebar.

## Flow

```text
SUPER+I
  Shortcuts.qml: screenState.settings = true (exclusive with other drawers)
  SettingsHost.qml: FloatingWindow; Loader builds Content
  settings/Content.qml
    SettingsContext    live state of every domain; summary and alert per page
    Nexus              sidebar: search, categories, results, compact mode
    SettingsHeader     back, breadcrumb path, summary, save indicator
    PageRegistry       destination id -> page component
    Loader             the one page that is open
      pages/*.qml          Home, About
      controls/SettingsPage.qml   the shared page container (width contract)
        sections/*.qml     each reads and writes its own service
        controls/*         SettingsGroup, SettingsFlow, SettingsColumns, SettingsCard,
                           SettingSelect, SettingSelectRow, SettingToggleRow, SettingSliderRow, SettingNavRow,
                           SettingActionRow, SettingValueRow, ThemePreview
  SettingsController   category, subpage, history, search, legacy deep links
  persistence          ~/.config/cortetsu/preferences.json
                       ~/.local/state/cortetsu/scheme.json
```

## Categories and pages

Grouped by what the user comes looking for.

| Category | Pages |
| --- | --- |
| Inicio | Desktop overview, status tiles, frequent switches, usual pages |
| Sistema | Pantalla, Sonido, Energía y batería, Ajustes por pantalla, Reloj y unidades |
| Red e Internet | Wi-Fi |
| Dispositivos | Bluetooth, Teclado y entrada, Touchpad y gestos, Atajos de teclado |
| Apariencia | Temas y colores, Fondo y widgets, Iconos, Ventanas |
| Escritorio | Hub y paneles, Lanzador y Overview, Notificaciones e indicadores |
| Apps y servicios | Capturas y grabación, Contextos, Automatización, Privacidad, Clima, Integraciones |
| Accesibilidad | Movimiento y contraste |
| Mantenimiento | Actualizar el sistema, Diagnóstico, Perfiles y recuperación, Componentes |
| Acerca de Cortetsu | Identity, components and their state, credits, documentation |

Apps y servicios › Integraciones no tiene interruptores: enseña el estado de cada sección del [Centro de Integraciones](INTEGRATIONS_CENTER.md) (`SUPER + O`) y la abre. Ahí se activa, se inicia sesión y se usa. En una instalación nueva todas vienen apagadas, y apagada no hace nada ([integraciones.md](roadmap/4.0-borrador/integraciones.md)). Al añadir una integración, se añade a una sección de `cortetsu/modules/center/CenterNav.js`, se actualiza `cortetsu/tests/test-integrations-list.sh` y se le da un caso en `scripts/features/test-integrations-disabled.py`.

A category has no page of its own: it opens on its first page, and the
sidebar lists the rest under it. A new page goes into the category where it
would be looked for, in `SettingsController.qml`; a new category needs more
than one page unless nothing else fits it. Every setting
of the previous eight pages is still present (`test-cortetsu-settings.py`
checks that every preference written has a reader and every section is shown
by some page). Old ids (`quick`, `general`, `bar`, `services`, `audio`,
`appearance`, `wallpaper`, ...) remain valid deep links through
`SettingsController.legacy`.

## Page anatomy and width contract

Settings combines the structure of Windows 11 Settings (WinUI 3 / Fluent 2)
with the density of GNOME Settings (libadwaita). The earlier Fluent-only plan
is in [SETTINGS_FLUENT.md](SETTINGS_FLUENT.md).

- Every page sits in `controls/SettingsPage.qml`: one column of at most 960 px,
  centred in the main panel. Only Inicio, Wi-Fi and Bluetooth set `wide` and
  use `SettingsColumns { split: true }`: two columns from 1008 px of content,
  one below.
- `SettingsGroup.layoutMode` picks the container:
  - `"cards"` (default): each row is its own 64 px card, 4 px apart. Primary,
    independent controls.
  - `"boxed"`: one card around compact 44 px rows with 1 px dividers. Dense
    lists, read-only data, related switches.
  - `"expander"`: a 64 px header with title, detail, optional control
    (`headerControls`) and a chevron; rows are folded by default, compact and
    without icons. Search opens it when the result is inside.
- A row shows only its own `leadingIcon`; it never inherits the group's icon.
- `SettingRow.propertyStyle` is for read-only data: muted label, prominent
  value in tabular monospace. `SettingFact` is one column of a property strip
  and `SettingKeycapRow` draws a chord as keycaps.
- A choice among named values is a `SettingSelectRow`. Its `presentation` is
  `auto` by default: joined segmented buttons for two or three short options,
  a dropdown otherwise. `dropdown` forces the list for dynamic values
  (resolutions, monitors, profiles).
- The sidebar is a NavigationView: the open subpage has a subtle ground and a
  3 x 16 px accent bar on its left edge, its category is marked without a
  second bar, and a category folded over its open subpage takes the bar.
  A long subpage name wraps to a second line. Pressing the open category folds
  or unfolds its subpages. The focus ring shows only when the keyboard put the
  focus on a row.

The runtime test checks, for every destination and at 1368×900, 880×620 and
1280×800: LayoutAudit finds nothing, the page fits, the margins differ by at
most 2 px, no visible control leaves the column, no name in the expanded
sidebar is cut, and the three split pages have the column count their width
calls for. The `primitives` scenario covers `layoutMode`, `presentation`,
`compact` and `propertyStyle`; `fluent` drives the dropdown from the keyboard.

## Rules for new pages

Pick one archetype before writing QML:

1. **Standard** (actions and configuration): 960 px column, `cards` for the
   main controls, `expander` for secondary options.
2. **Reference, telemetry or dense list**: `boxed` with `propertyStyle` rows.
3. **Master-detail** (networks, Bluetooth, devices): two columns from 1008 px,
   segmented tabs and the list on the left, properties and actions on the right.
4. **Visual gallery** (themes, wallpapers, icons): previews on top, text
   settings below in `boxed` or `expander`.
5. **Dashboard** (Inicio): hero and two balanced columns from 1008 px.

Never:

- inherit a group's icon into its rows, or repeat one icon in consecutive rows;
- use a dropdown for fewer than three options (segmented or a toggle);
- show static read-only data in a 64 px card (use a property row in `boxed`);
- nest an expander inside another;
- put more than one destructive action in a view, or leave one unconfirmed.

## Theme identity and colour precedence

A theme is more than a palette. `theme-profiles.json` sets, per theme (the three
classics here; the sixteen are in [THEMING.md](THEMING.md#los-dieciséis-temas)):

| | Ink | Washi | Kurogane |
| --- | --- | --- | --- |
| Material (`materialStyle`) | sumi wash, grain, hairline | paper lit from above, fibres, soft shadow, no edge | matte steel gradient, brushed streaks, crisp outline, bevel, corner marks |
| Headings | Rubik | Noto Serif, weight 500 | Adwaita Sans, small labels in capitals with tracking |
| Geometry | radius 8–28 | soft, 10–24 | angular, 2–8; buttons and chips square |
| Density | row 52 | airy, row 58, sections 40 | compact, row 44, control 30 |
| Motion | 200 ms | 240 ms | 120 ms |

`CortetsuInkPanel` draws the six materials and is under every large
surface and popout, so the identity reaches Settings, Bottom Hub, Dashboard,
launcher, Hardware Center, OSD, popouts and dialogs together.

Colour precedence, resolved once in `cortetsu-scheme effective` and shared by
QML and the native projections:

1. The theme's palette is the base.
2. A selected scheme (manual or from the wallpaper) overrides it. In Ink it
   overrides every role. Every other theme **owns its ground** (background,
   surfaces, text, outlines and terminal colours): the scheme only sets its
   accents, toned until they keep 3:1 on that ground, with containers rebuilt
   from them. Washi stays paper and Kurogane steel with any scheme, and the
   light or dark mode of a theme is fixed.
3. The user's per-theme tokens (Apariencia › Temas y colores › Material,
   tipografía y geometría) win over both.

## Resource model

- A closed Settings holds nothing: `SettingsHost` builds `Content` only while
  the window is visible.
- Only the selected page exists. Selecting another destroys it and builds the
  next one. Each subpage composes Cortetsu's existing feature sections; the
  sections keep their original service and persistence owners. Domain deep
  links such as `network` select their subpage (`wifi`).
  The page that is open is kept in `SettingsController`, so reopening returns
  to it.
- Settings adds no resident polling. Explicit palette, projection and profile
  actions run native helpers; Shortcuts requests its keybinding list when opened.
  Saving an integration change schedules synchronization after the preference
  write and drains the request when an existing operation becomes idle.
- The display colour filter is applied by `services/DisplayCalibration.qml`,
  which lives with the shell and restores a saved filter at start. It no longer
  depends on a Settings page having been built. The default is 4500 K; from
  6000 K up the page says it is barely visible. With a schedule the temperature
  is offered by day too. An order that `hyprsunset` refuses because it is still
  starting is sent again for up to a second.

## Reactivity contract

A change touches the properties that depend on it and nothing else.

| Change | What updates | What must not happen |
| --- | --- | --- |
| Colour token or scheme | `CortetsuDesign` tokens notify; colours repaint | No page, row, card or sidebar entry is recreated; Settings stays open |
| Scheme applied | `scheme.json` changes; `Schemes.currentScheme` follows it; the selected card moves | No catalogue reload, no second query for the current scheme |
| Catalogue gains or loses a scheme | One `Scheme` object and one card are added or removed | The other cards are not rebuilt |
| Filter text | Cards and rows are hidden | No model is replaced |
| Preference | One property; one write 300 ms after the last change | No write per slider step, no second write |
| Value changed outside Settings | The bound row follows | A dragged slider does not stop following |

`Schemes.currentScheme` is derived from `scheme.json` through `CortetsuColours`,
so a scheme set from the launcher, a terminal or the wallpaper is reflected with
no extra query. `cortetsu-scheme set` asks Hyprland for `reload config-only`:
the Lua config is read again for the border palette and the monitors are left
alone.

## States

A switch is bound to the real value and never flips on its own. Asking for a
change only calls the backend; the switch moves when the backend does.

| State | What is shown |
| --- | --- |
| In flight | The row says "Aplicando…" and ignores further presses |
| Applied | The switch moves; preferences show "Guardado" for two seconds |
| Failed | The switch stays on the real value; the row gives the reason in vermillion; the sidebar flags the category |
| Not available | The control is replaced by "No disponible" or a message saying what is missing; the rest of the page works |
| Save failed | "No se pudo guardar" stays in the header until a later write succeeds |

Destructive actions (clear the notification history, forget a network) need a
second press within four seconds.

## Volume and brightness feedback

Volume and brightness changes show the compact `MiniSlider` for 1.3 seconds.
It reads the confirmed PipeWire or monitor value, so repeated key presses update
the same item. Volume feedback appears only on the active screen; brightness
feedback appears on the screen whose monitor changed. The indicator has no
keyboard or pointer handlers, and its region is removed from the drawer input
mask so clicks pass through. Fullscreen suppresses the compact overlay.

Opening the full Quick Settings OSD remains an explicit action. It requests
OnDemand keyboard focus while open, and Escape closes it without giving focus
to transient volume or brightness feedback.

## Keyboard

| Key | Effect |
| --- | --- |
| `Tab`, `Shift+Tab` | Sidebar (collapse, search, current page's row), the header (back, close), then the page, top to bottom. Disabled and read-only rows are skipped |
| `Up`, `Down` in the sidebar | Open the previous or next page, into and out of each category; the focus moves with it |
| `Left` on a subpage row, `Enter` on its folded category | Fold the category's subpages, unfold them |
| `Right` in the sidebar, `Left` in the page | Enter the page, return to the sidebar |
| `Enter`, `Space` | Activate the focused control |
| `Enter`, `Space`, `Up`, `Down` on a dropdown | Open its list on the current value |
| `Up`, `Down`, `Home`, `End` in an open dropdown | Move the highlight; nothing changes yet |
| `Enter`, `Space` / `Escape` in an open dropdown | Take the highlighted value / close the list and keep the value (Settings stays open) |
| `Left`, `Right` on the clock grid | Move between options (`Up`, `Down` too) |
| `Left`, `Right`, `Home`, `End` on a slider | Change the value |
| `Ctrl+F` | Focus the search |
| `Down` in the search, then `Up`/`Down` | Move through the results |
| `Enter` in the search or on a result | Open the setting |
| `Alt+Left`, `Back` | Go back to the previous page, at the scroll position it was left |
| `Ctrl+PgDown`, `Ctrl+PgUp` | Next or previous category |
| `Escape` | Clear the search if it has text; otherwise close Settings |

The focused control is scrolled into view. Below 860 px of window content
the sidebar shows icons only, with the category and its state in a tooltip;
its button forces either mode.

## Existing preferences and control coverage

The Interface page exposes independent controls for fuzzy matching of actions
and schemes. The Notifications page exposes expanded popup bodies and the
Caps Lock, Num Lock, keyboard-layout, Do Not Disturb and now-playing toasts.
These eight settings already had shell consumers; the Settings controls now
have an isolated runtime scenario that toggles each value, checks the live
search policy for actions and schemes, confirms one debounced write for each
page's changes, and starts a fresh process to check restoration.
`test-cortetsu-toasts.py` and the keyboard-state runtime test cover the toast
owners separately.

Six old preferences belonged only to the retired top bar and were removed from
`CortetsuConfig`; old files load safely and those keys are ignored.
`test-cortetsu-settings.py` also fails if a control writes a preference with no
reader in the running shell.

## Checks

| Check | What it proves |
| --- | --- |
| `scripts/features/test-cortetsu-settings-runtime.py` | The real surface in Quickshell with service doubles and real key events: object identity through token, scheme, catalogue and preference changes; one page at a time; pending, failed and unavailable states; outside changes; keyboard; no leftover objects after 20 open and browse cycles; UI → owner → persistence → fresh-process restoration for migrated desktop-clock, Bottom Hub app-segment, Fahrenheit and fuzzy-search settings |
| `scripts/features/test-cortetsu-settings.py` | Every destination has a page; every preference written has a reader; one owner for `SUPER+I` |
| `paletteVariant`, `paletteVariantRestore`, `paletteVariantUnavailable` in `scripts/features/test-cortetsu-settings-runtime.py` | The variant control rejects unknown values, regenerates live Material colours from the saved seed, writes manual origin, restores after restart, explains the no-palette state and guards a direct launcher action |
| `migratedControls`, `migratedControlsRestore` in `scripts/features/test-cortetsu-settings-runtime.py` | Four migrated controls update their actual consumers, persist, and restore in a fresh HOME/XDG process |
| `existingPreferenceControls`, `existingPreferenceControlsRestore` in `scripts/features/test-cortetsu-settings-runtime.py` | Eight existing search, notification-expansion and toast settings update their owners, each page batches its changes into one write, and a fresh HOME/XDG process restores them |
| `cortetsu/tests/qml/settings/tst_SettingsNavigation.qml` | Search and movement as pure functions |
| `cortetsu/tests/qml/components/tst_StateMessage.qml`, `tst_Slider.qml` | The layout loop and the lost slider binding do not come back |
| `scripts/features/test-cortetsu-scheme.py` | `set` writes the state file and asks for a config-only reload; a failed `set` reloads nothing |

`CORTETSU_RENDER_DIR=<dir>` makes the runtime test save a PNG of every page at
1368 x 900, at 880 x 620 and on the `aura` scheme at 1280 x 800, plus each
failure and unavailable state.

The isolated visual comparison with end-4's pinned `settings.qml` was captured
on 2026-11-07. [The evidence page](history/reports/SETTINGS_VISUAL_QA_2026-11-07.md) links each
of the eight page pairs and Washi/Kurogane captures. It records the isolated
compositors and viewport sizes; Cortetsu keeps its own theme and groups controls
by its existing service owners.


## Global personalization

Quick Settings retains the existing Appearance page and adds reversible theme
previews, light/dark Material generation, explicit manual/automatic ownership,
independent compositor/Kitty/GTK/Qt integration controls and confirmed status.
Profile-specific UI/title/kanji families, radii, row height, section spacing,
material opacity/grain/hairline and reset controls use existing design tokens.
The Bottom Hub consumes the same geometry, material and border preferences while
preserving separate islands. Profiles export/import only visual state and keep
unrelated command, network and power preferences.

General includes optional bounded volume increases through CortetsuAudio. This
limits each request made by Cortetsu; it does not claim to control other mixers.
Interface includes a persisted OSD timeout used by both real timers; repeated
volume/brightness input restarts the compact timer. No emergency power or
suspension thresholds are changed.

See [the theming contract](THEMING.md) for precedence, compatibility, ownership,
partial failures and restoration. `globalPersonalisation` and
`globalPersonalisationRestore` in the runtime test exercise the new control flow
and recover it in a fresh process.


La acción **Paleta de comandos** del Launcher combina aplicaciones, acciones
internas, páginas de Ajustes, ventanas y fondos favoritos. Las categorías
también se seleccionan con Ctrl+Flecha izquierda o derecha. La lista recuerda
las últimas 20 entradas. El Launcher conserva su búsqueda y acciones
personalizadas.

**Sonido → Espectro de audio** solicita el visualizador compartido durante
la visita a la página. Usa CAVA cuando está disponible. El ecualizador usa
el filtro de PipeWire descrito en [AUDIO_EQ.md](AUDIO_EQ.md).

El editor de widgets permite **Ocultar en escritorio** y volver a mostrar
cada widget en su mismo monitor, tamaño y posición.

El reloj tiene tres caras (en línea, apilado y agujas) y el clima puede mostrar
las próximas seis horas; las dos opciones están en el editor, al seleccionar el
widget. **Agenda** enseña los cuatro próximos eventos y tareas de Google
Calendar, y solo se ofrece con esa integración encendida. **Concentración** es
el pomodoro del Calendario y del panel, con su botón. **Red** dibuja el último
minuto de bajada y subida.


## Settings 2.0 (diciembre de 2026)

**Apariencia › Ventanas.** Separación entre ventanas, margen al borde,
separación al cambiar de escritorio, grosor del borde, radio de las esquinas,
opacidad, desenfoque (intensidad y pasadas), sombra y animaciones de
ventanas. Se guarda en `preferences.json` (`windows`, solo lo cambiado) y
Hyprland lo lee al cargar su config; `HyprWindowStyle` pide la recarga cuando
la escritura llega al disco y la fila muestra el error si Hyprland no la
acepta. «Restablecer» pide confirmación. Ver
[ADR-009](architecture/adr-009-hyprland-reads-shell-preferences.md).

**Accesibilidad › Duración de las animaciones.** ×0,5 a ×2 sobre todos los
tokens de movimiento y sobre las animaciones de Hyprland. «Reducir
movimiento» sigue ganando y ahora también apaga las de ventanas.

**Accesibilidad › Tamaño del texto.** Cuatro factores de 85 % a 125 %, en
pasos de 5 %, uno por función: etiquetas y texto secundario (tokens de
12 px o menos), texto de la interfaz (13-15 px), títulos (16-22 px) y cifras
grandes (más de 22 px). Los aplica `CortetsuText` mediante
`CortetsuConfig.textPx(textSize)` (`CortetsuTypography.textRole` /
`scaledPx`), así que la familia, el peso y la paleta de cada tema no cambian
y las superficies crecen con su `implicitSize`. No afecta a los iconos ni a
los 52 textos que fijan `font.pixelSize` directamente (tinta, reloj del
escritorio, glifos). Prueba: `test-cortetsu-text-scale.py` y
`windowStyle`/`windowStyleRestore` en `test-cortetsu-settings-runtime.py`
(guardado y relectura).

**Perfiles y recuperación.** El perfil visual incluye ventanas y duración de
animaciones. «Deshacer la última importación» repone el tema y los ajustes
visuales del respaldo que cada importación guarda en
`$XDG_STATE_HOME/cortetsu/theme-backups/`, conserva lo demás y consume ese
respaldo, así que repetirlo retrocede una importación más.

| Prueba | Qué demuestra |
| --- | --- |
| `scripts/features/test-cortetsu-window-style.py` | El `hyprland.lua` real, con `hl` simulado, aplica, recorta e ignora valores como la UI; escala las animaciones; un JSON roto avisa |
| `windowStyle`, `windowStyleRestore` en `test-cortetsu-settings-runtime.py` | UI → preferencia → una recarga de Hyprland por cambio → restauración en un proceso nuevo sin recargar |
| `visual_profile_carries_window_look_and_last_import_can_be_undone` en `desktop-runtime-rs/tests/theme_sync.rs` | Exportar, importar, deshacer y rechazar perfiles inválidos |
| `test_motion_scale_multiplies_every_duration` en `tst_MotionTokens.qml` | La escala multiplica cada duración y «Reducir movimiento» gana |

La matriz frente a end-4, Caelestia y Nebula está en
[roadmap/settings-2.0/MATRIZ_COMPARATIVA.md](roadmap/settings-2.0/MATRIZ_COMPARATIVA.md).

### Entrega final de Settings 2.0

**Volver al valor predeterminado, ajuste por ajuste.** Interruptores,
deslizadores y grupos de opciones muestran un botón `restart_alt` solo
mientras su valor difiere del predeterminado. El predeterminado sale de
`CortetsuConfig.defaults`, capturado una vez antes de leer
`preferences.json` (`defaultOf(ruta)`), así que no hay una segunda tabla de
valores. El botón reutiliza la señal de cambio de cada fila (`toggled`,
`moved`, `chosen`): pasa por los mismos límites y efectos que un cambio
manual y no toca los demás ajustes. Tokens del tema y Ventanas usan el valor
del tema o `WindowStyle.DEFAULTS`; los estados de dispositivos (volumen,
No molestar, modos de pantalla) no son preferencias y no lo llevan.

**Escritorio › Lanzador y Overview.** Columnas como máximo (1–6), tamaño de tarjetas,
separación, qué ventanas lista (todas, las de esa pantalla, las del escritorio
activo), orden (escritorio, uso reciente por `focusHistoryID`, título), vista
previa (captura al abrir, en vivo o solo icono, que no captura nada) y realce
de la tarjeta seleccionada. `overview` en `preferences.json` guarda solo lo
cambiado (`OverviewStyle.js`).

**Apariencia › Iconos.** Lista los temas instalados en las rutas XDG
(`cortetsu-scheme icons list`) con seis iconos propios de cada uno, resueltos
también por `Inherits`; omite temas de cursor y `hicolor`. Elegir uno escribe
`org.gnome.desktop.interface icon-theme` y, con `qtengine`, su `iconTheme`.
«Usar el tema del sistema» repone lo que había antes del primer cambio
(`theme-backups/icon-theme.json`). Al arrancar, si otro programa cambió el
tema, Cortetsu vuelve a aplicar la elección guardada. GTK cambia al momento;
las aplicaciones Qt, al reabrirlas.

«Conseguir más iconos» ofrece una lista fija de temas de `extra` con su
licencia y la página de cada proyecto, más la wiki de Arch. «Instalar» pide
confirmación y ejecuta `pkexec /usr/bin/pacman -S --needed --noconfirm --
<paquete>` (`cortetsu-scheme icons install`), que solo acepta los nombres del
catálogo (`CATALOG` en `icon_theme.rs`). No refresca la base de pacman (`-y`
sería una actualización parcial): si la descarga falla por una base vieja, hay
que actualizar primero en Ajustes › Actualizaciones. El shell no descarga ni
descomprime temas por su cuenta; los de AUR o de otras fuentes se instalan a
mano y aparecen en la lista al reabrir la página. Para retirar uno:
`sudo pacman -Rns <paquete>`.

**Sistema › Ajustes por pantalla.** Capa general con excepciones: cada
pantalla puede tener su propio valor para columnas, tamaño de tarjetas,
alcance y vista previa del Overview, separación de islas del Hub, posición
del Hub (anclaje, distancia a la esquina y punto libre), espacios visibles,
borde del indicador de volumen y brillo (arriba o abajo, siempre fuera del
Hub), avisos emergentes en esa pantalla y transparencia de las superficies. Sin excepción, hereda el valor general y cambia con él. La pantalla
se reconoce por modelo y número de serie, así que al reconectarla en
cualquier puerto recupera sus excepciones; las desconectadas siguen listadas
y se pueden olvidar. Ver [ADR-010](architecture/adr-010-per-screen-preferences.md). El orden de las islas del Hub y sus partes ocultas también pueden ser propios de una pantalla; una de las dos entradas a Ajustes, «Modo» o «Estado», se queda siempre.

| Prueba | Qué demuestra |
| --- | --- |
| `perSetting`, `perSettingRestore` en `test-cortetsu-settings-runtime.py` | Reinicio de un ajuste sin tocar otros; Overview; excepción por pantalla, herencia, otro puerto, desconectada; tema de iconos aplicado a GSettings, vuelta al sistema y persistencia tras reiniciar; instalación desde el catálogo con confirmación (pacman y pkexec simulados) |
| `scripts/features/test-cortetsu-screen-prefs.py` | Saneado, herencia, claves por modelo y serie, olvido y paridad con el validador nativo; borde del OSD, avisos y transparencia por pantalla |
| `icon_theme::tests` en `desktop-runtime-rs` | Listado XDG, herencia de iconos, exclusión de cursores y `hicolor`, rutas no válidas; `install` solo acepta paquetes del catálogo |
| `visual_profile_carries_overview_icons_and_screens_and_old_profiles_keep_them` | Perfiles con las claves nuevas; un perfil antiguo no las borra; valores inválidos se rechazan |
