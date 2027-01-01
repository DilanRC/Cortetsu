# Launcher: Zero-Caelestia migration

The launcher used to be built from 9 Caelestia patches stacked on top of
upstream `modules/launcher/*.qml`:

- 5 "base" patches rewrote the widget itself (grid layout, favourites,
  scoped app launching, dock offset, wallpaper-on-top layout):
  `AppList.qml.patch`, `Content.qml.patch`, `ContentList.qml.patch`,
  `Wrapper.qml.patch`, `services__Apps.qml.patch`.
- 4 more patches were stacked **on top of** those (applied later in
  `MANIFEST.tsv` order) purely to swap every remaining
  `GlobalConfig.launcher.*` / `GlobalConfig.general.apps.terminal`
  reference for `CortetsuConfig.*`: `CortetsuConfig.qml.patch` (touched
  `AppList.qml` + `services/Apps.qml`), `CortetsuConfigMore.qml.patch`
  (touched `ContentList.qml` + the now-dead `items/CalcItem.qml`),
  `SearchPreferences.qml.patch` (touched `services/Actions.qml`,
  `services/Schemes.qml`, `services/M3Variants.qml`), and
  `RemainingConfig.qml.patch` (touched `Content.qml` + the now-dead
  `items/AppItem.qml`).

All 9 are gone. The launcher now lives entirely as first-party QML under
`cortetsu/modules/launcher/`, which `cortetsu/bin/build-runtime.sh` copies
straight over whatever the upstream archive + remaining patches produce
(`cp -a cortetsu/modules/. STAGING/modules/` runs *after* patches are
applied). Editing the launcher is now a normal QML edit, not a diff
against a moving upstream target.

## Why `items/AppItem.qml` and `items/CalcItem.qml` were left behind

The original `AppList.qml.patch` replaced the whole `ListView` with a
`GridView` and inlined every delegate (`appDelegate`, `actionDelegate`,
`calcDelegate`, `schemeDelegate`, `variantDelegate`) directly in
`AppList.qml`, dropping `import qs.modules.launcher.items` entirely.
Verified against the exact pinned upstream commit
(`caelestia-shell@24aa15ee`, tag `v2.4.0`): nothing else in the upstream
tree references `AppItem`, `ActionItem`, `CalcItem`, `SchemeItem`, or
`VariantItem` by type name (`WallpaperList.qml` does `import "items"` but
only uses `WallpaperItem`, which is untouched by any of our patches).
Those five files are dead code post-migration. We do not carry them
forward into a `launcher/items/` folder; they stay as
unreferenced, harmless leftovers in the ephemeral upstream build
staging directory.

## Fuzzy search preferences

Upstream `GlobalConfig.launcher.useFuzzy` was a four-key object. Cortetsu keeps
`useFuzzyApps` for applications (ranking in `services/AppSearch.js`: name, words,
initials, generic name and keywords, loose letters, comment; recent ones break
ties), `useFuzzyWallpapers` for the
wallpaper picker, and the existing `useFuzzyActions` and `useFuzzySchemes`
preferences now control their matching live launcher searchers. Their
defaults are `true`, matching the prior fuzzy behavior.

`launcher.maxShown` and `launcher.maxWallpapers` are retired: the app grid
scrolls through every result and the wallpaper strip keeps its layout ceiling
of 12. The keys are still read and saved so older preference files round-trip,
but nothing applies them.

## Terminal command: two sources of truth, on purpose (for now)

`GlobalConfig.general.apps.terminal` fed two different consumers:

1. **Hyprland itself** — `dotfiles/home/.config/hypr/variables.lua` sets
   `vars.terminal = "/home/dilan/.local/bin/kitty-tab"`, consumed by
   Hyprland's own keybinds (e.g. `Super+Return`) to spawn an interactive
   terminal session. This is Lua, loaded by Hyprland directly, and is
   **not owned by this task**.
2. **The QML launcher** — `CortetsuConfig.qml`'s `terminalCommand`
   (`list<string>`, default `["kitty"]`) is used by
   `cortetsu/modules/launcher/AppList.qml` (calc "open in terminal") and
   `cortetsu/modules/launcher/services/Apps.qml` (`entry.runInTerminal`
   app launches via `wrap_term_launch.sh`). This needs an argv list, not
   a single string, because it's spliced into `Quickshell.execDetached`
   command arrays alongside extra arguments.

**Decision:** these stay two independently configured values. They are
not accidentally duplicated — they were already two different upstream
fields feeding two different runtimes, `CortetsuConfig.terminalCommand`
already existed before this task, and this migration only removed the
`GlobalConfig` middleman for the QML side. Unifying them (e.g. Hyprland's
Lua reading `terminalCommand[0]` out of `~/.config/cortetsu/preferences.json`
at reload) is a real option, but it means teaching the Hyprland config
loader to parse JSON at startup, which is Hyprland/dotfiles-platform
territory (see `feat(hyprland): zero-caelestia hypr-user.lua/hypr-vars.lua`
and related commits), not launcher territory, and is out of this task's
scope per the coordinator's instructions. **If a future task unifies
Hyprland config loading around `preferences.json`, `vars.terminal` should
be re-pointed at `terminalCommand[0]` then** — flagging here so it isn't
lost.

## Verification

`git archive` at the pinned upstream commit
(`caelestia-shell@24aa15eefdb146350d2548c0a015b04eddbd1008`, tag
`v2.4.0`, matching `caelestia/compatibility.json`) was fetched from the
already-cached local checkout
(`~/.local/share/caelestia-custom-system/upstream-git`), and all 9
retired patches were applied to it in `MANIFEST.tsv` order with real
`patch -p1` (not by hand-reconstructing diffs) to produce the exact
pre-migration output. That output was diffed against
`cortetsu/modules/launcher/*` to confirm behavioural parity, and grepped
to confirm zero `GlobalConfig` references either way (the old patch
stack already fully eliminated `GlobalConfig` from the *built* output —
this migration's value is retiring the 9-patch dependency chain itself,
not reducing a runtime `GlobalConfig` count that was already zero).

Regression coverage: `scripts/features/test-cortetsu-launcher.py` (new),
and `scripts/features/test-launcher-process-scope.py` (updated to assert
against the first-party files instead of the retired patches), both in the
static CI list. The original `test-cortetsu-config.py` tested the retired
Python config helper and was deleted with it.

## Layout variants (QML Next)

«Estilo del lanzador» in Settings › Lanzador (`SurfaceRegistry.js`, component
`launcher`; IPC `variants set launcher`):

- `standard` «Completo»: grid, categories, favourites and, from 1360 px of
  window width, the navigation and side columns.
- `classic` «Clásico»: one 520 px list under the search, 44 px rows, favourites
  first (by name) and the rest in the «Ordenar» order. No categories while browsing; the
  navigation, favourites, header and side column are not built. The «Ordenar»
  and grid/list buttons live in that header: the sort set there still applies,
  grid/list does not.

Both are `Content.qml` and `AppList.qml`; search, commands, the application menu
and the wallpaper picker are shared. The view is kept between openings, so
closing the launcher, or switching its layout, puts the list back at the top
with the first row selected (the other layout may not show the old selection). `test-cortetsu-launcher-variants-runtime.py`
covers it.

## Search providers and secondary actions (Launcher 2.0)

`services/LauncherProviders.js` is the registry: nine ids, their default order
and which prefix mode each one owns. Two preferences hold the user's choice,
`launcherProviderOrder` and `launcherProvidersOff`; both empty is the behaviour
from before this change. Ajustes › Lanzador › Proveedores edits them.

| Id | Switched off |
|---|---|
| `wallpapers` | `>wallpaper` does nothing; no favourites in the palette |
| `actions` | no command rows after `>`; no actions in the palette |
| `calc` | `>calc` does nothing and `qalc` never starts |
| `files` | `>files` and `>proy` do nothing, `plocate` and the project readers never start; the action rows go |
| `emoji` | `>emoji` does nothing and `cortetsu-emoji` never starts |
| `schemes` | `>scheme` and `>variant` do nothing and `cortetsu-scheme` never starts |
| `pages` | that section leaves the palette |
| `windows` | that section leaves the palette; `>tmux` does nothing and `cortetsu-project` never starts for it |
| `apps` | that section leaves the palette; a search without prefix always finds applications |

The order is the order of the palette's sections (recently chosen rows still
lead) and of the quick commands beside the grid. A prefix mode shows one
provider at a time, so the order does not change it.

Shift+Enter runs the selected result's one secondary action, named under the
list: an application opens a new window (the entry's own new-window action if
it declares one, else another launch), a file or wallpaper opens its folder, a
calculation opens in `qalc -i`, and every other row copies its name (a variant,
its id).

The calculator is `services/Calc.qml`, one `qalc -t` per settled expression,
inside `bwrap` (no network, no home, no `/run`, nothing writable): qalc has
functions that run programs, and the expression is evaluated before Enter.
Before this change the mode called `Qalculator`, a type of the Caelestia plugin
that the launcher no longer imports, and never showed a result. `Calc` and
`Files` share the TR-04 contract: an answer for a query the user already left
is dropped.

### Calculator history and text case (4.0 F5, L-1)

- **Historial.** Enter on a calculation copies the result and remembers the pair
  in `~/.local/state/cortetsu/launcher-calc-history.json` (runtime state, next
  to `launcher-recent.json`): newest first, one entry per expression (a repeat
  moves to the top with the latest result), twenty at most, expressions and
  results up to 512 characters. A failed or empty result is not remembered; a
  missing or damaged file is an empty history. A result qalc marks `error: ` or `warning: ` is not remembered; the one already on top is not rewritten; the file is written atomically, and a result copied before the file was read is merged on load. «Abrir en qalc» (Shift+Enter)
  does not record. With nothing typed after `>calc `, the list shows the saved
  calculations: Enter puts the expression back in the search box (it evaluates
  again) and Shift+Enter copies its result. The policy is the pure
  `services/CalcHistory.js`; `Calc.qml` owns the file.
- **`>caso texto`.** Offers the text as MAYÚSCULAS, minúsculas, Título,
  camelCase, PascalCase, snake_case, kebab-case and CONSTANT_CASE; Enter copies
  the selected spelling with `wl-copy -- <valor>` (argv, no shell). The logic is
  the pure `services/TextCase.js`: words are runs of letters and digits (accents
  and ñ included, decomposed accents rejoined), split by any other character,
  by `fooBar` changes and at the end of an acronym (`XMLHttp` → `XML`,
  `Http`); the identifier cases drop their row when the text has no words. The
  mode belongs to the `actions` provider: switching it off turns `>caso` off.
  A quick command «Cambiar mayúsculas» leads to it. A text over 8192 characters gives no rows, only a message.
- **Límites conocidos.** Words are split by letters and digits as the JS engine
  classifies them: scripts without case (CJK) count as letters but keep their
  form, and an apostrophe splits a word (`it's` → `it`, `s`). The history is
  plain text in the user's state directory (expressions may be private); delete
  the file to clear it.

Tests: `cortetsu/tests/qml/launcher/tst_CalcHistory.qml` and `tst_TextCase.qml`
(policy; `build-regressions.sh` now runs the `launcher` suite) and the history
and `caso` steps of the runtime regression below.

Regression: `scripts/features/test-cortetsu-launcher-providers-runtime.py`.

## Recent projects (`>proy`, F5 L-2)

`>proy texto` lists the folders and workspaces that VS Code (and Code -
Insiders, Code - OSS, VSCodium, Cursor) and the JetBrains IDEs remember, each
row with the name, the shortened path and the editor. Enter opens the project
with that editor by argv through `cortetsu-launch-persistent` (never `sh -c`);
Shift+Enter opens the folder. It hangs from the `files` provider on purpose:
a new provider id would need its own row in Ajustes and in the saved order, and
both modes are local lookups, so one switch turns both off (the row is named
«Archivos y proyectos»). `Proyectos recientes` is also a command row.

Sources, read-only, all local:

| Editor | File | What is read |
| --- | --- | --- |
| VS Code | `~/.vscode-shared/sharedStorage/state.vscdb` | the same list, where VS Code 1.151 moved it; read before the older place |
| VS Code variants | `$XDG_CONFIG_HOME/<Code\|Code - Insiders\|Code - OSS\|VSCodium\|Cursor>/User/globalStorage/state.vscdb` | `history.recentlyOpenedPathsList` (folders and `.code-workspace`), through `sqlite3 -readonly` when it is on PATH |
| VS Code variants | `.../globalStorage/storage.json` | `openedPathsList`, `windowsState`, `backupWorkspaces.folders` (older builds; this machine's file keeps no list, the DB does) |
| JetBrains | `$XDG_CONFIG_HOME/JetBrains/<Producto><versión>/options/recentProjects.xml` | the `<entry key>` projects by newest `activationTimestamp`, and the older `recentPaths` list |

`$XDG_CONFIG_HOME` is honoured when absolute, else `~/.config`. Files that are symlinks (`find -L`) are read.

Rules: only `file://` URIs and absolute paths (remote URIs, relative paths and
paths with line breaks are dropped); only editors with an executable on PATH
(`code`, `code-oss`, `datagrip`, `phpstorm`, `codium`, `cursor`, ...; Code - OSS never falls back to `code`), found with one
`which`; at most 30 paths per source (so a long VS Code history cannot hide JetBrains); only paths that still exist (one `find p… -maxdepth 0`). A missing or
corrupt file contributes nothing. The parsers are pure functions in
`services/ProjectRecents.js`; `services/Projects.qml` chains the argv reads one
at a time (`which`, `find`, `sqlite3`, `tail -v`, `find`) and keeps the result
for 30 s: the files are read when `>proy ` is typed, never per key (typing
filters the cached list) and never while the mode is off.

Where it can fail: a VS Code build that moves its history again (1.151 did: the
list was empty until the new place was added) or renames the key lists nothing from that editor (storage.json
still helps); `sqlite3` missing skips the DB; `sqlite3` runs with a 500 ms busy timeout and, if it fails or is missing, the empty list says so; a JetBrains product without a
launcher on PATH (Toolbox scripts live elsewhere) is not listed; a stale
`state.vscdb` WAL can lag a few seconds behind the editor.

Regressions: `cortetsu/tests/test-project-recents.node.js` (parsers, corrupt
and hostile input, a red control for remote URIs) and
`scripts/features/test-cortetsu-launcher-projects.py` (the real service in
Quickshell over a temporary home with a real SQLite history, a corrupt file,
a missing editor and a vanished folder).

## Project space

Ajustes › Lanzador › «Al abrir un proyecto» marks what opens with the editor:
«Terminal en su carpeta» and «Navegador en la página del repositorio»
(preference `projectSpace`, a list of `terminal` and `browser`). Empty, the
default, `>proy` behaves as above and `cortetsu-project` is never called.

With something marked, Enter calls `cortetsu-project open JSON`
(`cortetsu/desktop-runtime-rs/src/project.rs`):

- **First time.** The parts open in a free workspace of the focused output. If a
  window of that editor already shows the project, its workspace is used.
- **Again.** It goes back to those windows and opens only the part that was
  closed. A window is known by its address, process and stable identifier, kept
  in `$XDG_RUNTIME_DIR/cortetsu/projects.json`, so nothing survives a restart.
- **The page** is the one of the `origin` remote, always `https` and without the
  credentials the remote may hold. With no remote, a new empty window. The
  browser is the default of the session.
- **Slow programs.** Windows are recognised as Hyprland announces them, for 25 s
  at most, and moved to the project without changing where you are. The helper
  then ends; nothing stays resident. Another project asked for meanwhile waits for
  that, so it can take as long to open.

Limits: a program that opens later than that, or whose class has nothing to do
with its executable, stays where it appeared and is not remembered. The title is the
only thing an editor tells of a window, so a window that is already open is taken for a
project only when it is the only one with that title and no other recent project has the
same folder name (7.1). Otherwise the editor is asked for the full path.

### Antes de abrir (7.0)

`cortetsu-project plan JSON` dice qué haría `open` sin hacerlo: por cada parte
`open`, `launch` o `missing`, y el escritorio. La fila seleccionada lo muestra. Si
falta un programa, el primer Intro lo dice y el segundo abre lo demás; `open` se niega
si falta otro que no esté en `accepted`, y lo avisa con una notificación. Un proyecto puede proponer una escena (Ajustes → Fondo →
Escenas → «Proponerla con un proyecto»); nunca la aplica solo.

Desde la 7.2:

- Intro vuelve a leer el plan antes de abrir. Si entre medias falta otro programa, la
  fila dice «Ha cambiado» y hace falta otro Intro.
- Un plan que no se pudo leer (salida rota, error, 5 s sin respuesta) no es un plan sin
  faltas: la fila dice el motivo, Intro lo reintenta y no se abre nada.
- Varios Intro seguidos abren una vez. Cambiar de fila o cerrar antes de la respuesta
  la cancela.
- Dos proyectos con el mismo nombre llevan la carpeta que los distingue: «tienda (ana)».

Prueba: `scripts/features/test-launcher-project-plan-runtime.py`.

## Acciones con nombre propio (7.0)

- Cada acción tiene palabras alternativas y se busca sin tildes: «monitor» encuentra
  Pantallas; «por que», «¿Por qué está así?».
- Si ninguna aplicación coincide, la búsqueda normal enseña la paleta. No ejecuta el
  texto escrito.
- Una acción que no puede funcionar sigue en la lista, apagada y con el motivo.
- Una acción marcada `dangerous` pide un segundo Intro. Escribir o cambiar de fila lo anula.
- Mover la selección la fija para esa búsqueda: un resultado que llega tarde no
  cambia lo que hará Intro. Si lo elegido desaparece (se desinstala, se cierra),
  Intro no hace nada hasta elegir otra vez (7.1), y el pie del lanzador lo dice (7.2).
- «Ver operación pendiente» aparece solo si hay una escena en prueba o un contexto a
  medias, y lleva a donde se resuelve (7.1).

## tmux sessions (`>tmux`)

`>tmux texto` lists the sessions of the user's tmux server: name, windows, folder and
whether a terminal shows them. Enter goes to that terminal, also in another output or
workspace, or opens one attached to the session. The list is read once when the mode
is entered; with no server running it is empty, and asking does not start one.
Shift+Enter copies the name.

Regression for both: `scripts/features/test-project-space-nested.py` (nested Hyprland
with two outputs, one of them removed halfway; the real tmux with its own server).
