pragma Singleton

import ".."
import "../.."
import QtQuick
import Quickshell
import Quickshell.Io
import "../../settings" as Settings
import "../../CortetsuOverlayPolicy.js" as OverlayPolicy
import "../../WindowPrivacy.js" as WindowPrivacy
import "../../../services"
import "../../../utils"
import "LauncherProviders.js" as Providers
import "AppSearch.js" as AppSearch
import "../../center/CenterNav.js" as Nav

Searcher {
    id: root

    function transformSearch(search: string): string {
        return search.slice(CortetsuConfig.actionPrefix.length);
    }

    // Found by what it is called and by what else people call it.
    function selector(item: var): string {
        return `${item.name} ${item.aliases}`;
    }
    keys: ["name", "aliases"]
    weights: [1, 0.7]

    list: variants.instances
    // The action that asked for a second Enter; moving away or typing drops it.
    property string armed: ""
    property var paletteHistory: []
    property FileView paletteHistoryStore: FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/palette-recent.json`
        printErrors: false
        watchChanges: false
        onLoaded: {
            try {
                const ids = JSON.parse(text());
                if (Array.isArray(ids))
                    root.paletteHistory = ids.filter(id => typeof id === "string" && id.length <= 512).slice(0, 20);
            } catch (_) {}
        }
    }

    readonly property var paletteCategories: [
        { id: "", label: qsTr("Todo") }, { id: "app", label: qsTr("Aplicaciones") },
        { id: "acciones", label: qsTr("Acciones") }, { id: "ajustes", label: qsTr("Ajustes") },
        { id: "ventanas", label: qsTr("Ventanas") }, { id: "fondos", label: qsTr("Fondos") }
    ]

    readonly property var favoriteLabels: {
        const favorites = Orbital.preferences.favorites || [];
        const wanted = new Set(favorites);
        const names = new Map((Orbital.libraryCatalog?.entries || [])
            .filter(item => wanted.has(item.location)).map(item => [item.location, item.title]));
        return favorites.map(location => ({
            location,
            name: names.get(location) || Orbital.libraryView.favoriteTitles?.[location]
                || location.split("/").pop() || qsTr("Fondo favorito")
        }));
    }

    // A private window is offered, and found, by its application only.
    function windowTitle(window: var): string {
        return WindowPrivacy.title(window.lastIpcObject?.class, window.lastIpcObject?.title ?? "", CortetsuConfig.privateApps,
            qsTr("Ventana privada de %1").arg(window.lastIpcObject?.class ?? ""));
    }

    function parsePaletteQuery(query: string): var {
        const trimmed = query.trim();
        const filter = /^(app|acciones|ajustes|ventanas|fondos):\s*/i.exec(trimmed);
        return { category: filter?.[1].toLocaleLowerCase() ?? "", query: trimmed.slice(filter?.[0].length ?? 0) };
    }

    function palette(query: string): var {
        const parsed = parsePaletteQuery(query);
        const category = parsed.category;
        const needle = AppSearch.plain(parsed.query);
        const contains = (...fields) => fields.some(value => AppSearch.plain(value).includes(needle));
        const off = CortetsuConfig.launcherProvidersOff;
        const on = provider => Providers.on(off, provider);
        const entry = (id, name, icon, desc, action, secondary) => ({
            id, name, icon, desc, secondary,
            onClicked(list) {
                root.paletteHistory = [id].concat(root.paletteHistory.filter(item => item !== id)).slice(0, 20);
                root.paletteHistoryStore.setText(JSON.stringify(root.paletteHistory));
                action(list);
            }
        });
        const actions = (category && category !== "acciones") || !on("actions") ? [] : root.list.filter(action => action.paletteAllowed && contains(action.name, action.summary, action.aliases))
            .map(action => entry(`action:${action.name}`, action.name, action.icon, action.desc, list => action.onClicked(list)));
        const pages = (category && category !== "ajustes") || !on("pages") ? [] : Object.values(Settings.SettingsController.pages).filter(page => contains(page.title, page.detail, page.keywords))
            .map(page => entry(`settings:${page.id}`, page.title, page.icon, qsTr("Ajustes · %1").arg(page.detail), list => {
                list.screenState.launcher = false;
                Settings.SettingsController.select(page.id);
                OverlayPolicy.open(CortetsuShellState.allStates(), list.screenState, "settings");
            }));
        const windows = (category && category !== "ventanas") || !on("windows") ? [] : CortetsuHypr.toplevels.values.filter(window => CortetsuHypr.isTaskbarToplevel(window)
                && contains(root.windowTitle(window), window.lastIpcObject?.class))
            .map(window => {
                const address = window.address;
                return entry(`window:${address}`, root.windowTitle(window) || window.lastIpcObject?.class, "select_window", qsTr("Ventana abierta"), list => {
                    if (!CortetsuHypr.toplevels.values.some(item => item.address === address && CortetsuHypr.isTaskbarToplevel(item)))
                        return;
                    list.screenState.launcher = false;
                    CortetsuHypr.focusWindow(address);
                });
            });
        const apps = (category && category !== "app") || !on("apps") ? [] : Apps.find(needle)
            .map(app => entry(`app:${app.id}`, app.name, "apps", qsTr("Aplicación"), list => {
                list.screenState.launcher = false;
                Apps.launch(app);
            }, Apps.newWindowAction(app)));
        const favorites = (category && category !== "fondos") || !on("wallpapers") ? [] : root.favoriteLabels
            .filter(item => contains(item.name, qsTr("Fondo favorito"))).slice(0, 80)
            .map(item => entry(`wallpaper:${item.location}`, item.name, "wallpaper", qsTr("Fondo favorito"), list => {
                list.screenState.launcher = false;
                Orbital.requestSteam("", true, item.location);
                WallpaperController.openActive();
            }));
        const sections = { wallpapers: favorites, actions, pages, windows, apps };
        const results = Providers.order(CortetsuConfig.launcherProviderOrder).reduce((all, id) => all.concat(sections[id] ?? []), []);
        if (needle)
            return results.slice(0, 80);
        // Recently chosen first; the rest keep the order of the providers
        // (this engine's sort is not stable).
        const ranks = new Map(root.paletteHistory.map((id, rank) => [id, rank]));
        const recent = results.filter(row => ranks.has(row.id)).sort((a, b) => ranks.get(a.id) - ranks.get(b.id));
        return recent.concat(results.filter(row => !ranks.has(row.id))).slice(0, 80);
    }

    // The one thing that waits for the person, with the page that answers it.
    readonly property var pending: DesktopScenes.previewing ? { text: qsTr("Una escena en prueba: quédatela o vuelve"), page: "" }
        : CortetsuContexts.leftover.length > 0 ? { text: qsTr("Ajustes que dejó puestos otra versión"), page: "contexts" }
        : CortetsuContexts.waiting ? { text: qsTr("Un contexto a medio activar"), page: "contexts" } : null

    readonly property var builtins: {
        const ipc = (...args) => ["cortetsu", "shell", "ipc", ...args];
        const surface = name => ipc("drawers", "open", name);
        const settings = page => ["settings", page];
        return [
            { name: qsTr("Paleta de comandos"), icon: "terminal", description: qsTr("Busca aplicaciones, ajustes, ventanas y acciones juntas"), command: ["autocomplete", "paleta"] },
            { name: qsTr("Captura de área"), icon: "screenshot_region", description: qsTr("Selecciona un área o una ventana y la captura"), command: ipc("picker", "open") },
            { name: qsTr("Captura congelada"), icon: "photo_camera", description: qsTr("Congela la pantalla antes de elegir el área"), command: ipc("picker", "openFreeze") },
            { name: qsTr("Grabar área"), icon: "screen_record", description: qsTr("Elige un área y empieza a grabarla"), command: ipc("picker", "record") },
            { name: CortetsuRecorder.running ? qsTr("Detener grabación") : qsTr("Grabar pantalla"), icon: CortetsuRecorder.running ? "stop_circle" : "radio_button_checked", description: CortetsuRecorder.running ? qsTr("Termina y guarda la grabación en curso") : qsTr("Graba la pantalla completa"), command: ["cortetsu-record", CortetsuRecorder.running ? "stop" : "start"] },
            { name: qsTr("Selector de color"), icon: "colorize", description: qsTr("Elige un color de la pantalla y lo copia"), command: ["hyprpicker", "--autocopy"] },
            { name: qsTr("Fondo aleatorio"), icon: "shuffle", description: qsTr("Aplica un fondo al azar de tu carpeta"), command: ipc("cortetsu-wallpaper", "random") },
            { name: qsTr("Atenuar el fondo"), icon: "brightness_6", description: qsTr("Oscurece el fondo en pasos de 20 % (ahora %1 %); tras 80 % vuelve a 0").arg(CortetsuConfig.wallpaperDim), command: ipc("cortetsu-wallpaper", "dimStep") },
            { name: qsTr("Fondos de pantalla"), icon: "wallpaper", description: qsTr("Abre el selector de fondos"), command: surface("wallpaperManager") },
            { name: qsTr("Fondos animados de Steam"), icon: "animation", description: qsTr("Wallpaper Engine en Orbital: aplicar, detener y perfiles por monitor"), command: ["orbital-steam"] },
            { name: qsTr("Fondos favoritos"), icon: "star", description: qsTr("Abre los favoritos guardados en Orbital"), command: ["orbital-favorites"] },
            { name: qsTr("Centro de Integraciones"), icon: "hub", description: qsTr("GitHub, Vercel, agenda, sistema, red y clima en una ventana (SUPER+O)"), command: ["center", "home"] },
            // Only what is on: an entry to something off would lead to a switch.
            // Tareas has a row of its own, that also says when it is off.
            ...Nav.all().filter(entry => entry.id !== "tasks" && entry.ids.length > 0 && CortetsuConfig.integrationEnabled(entry.ids[0])).map(entry => (
                { name: qsTr("Centro: %1").arg(entry.title), icon: entry.icon, description: qsTr("Abre %1 en el Centro de Integraciones").arg(entry.title), command: ["center", entry.id] })),
            { name: qsTr("Batería"), icon: "battery_full", aliases: qsTr("energía carga autonomía cargador"), description: qsTr("Nivel, salud y perfil de energía"), command: ipc("hardwarePage", "show", "power"),
                needs: "battery" },
            { name: qsTr("¿Por qué está así?"), icon: "help", aliases: qsTr("por qué motivo quién cambió decisión regla"), description: qsTr("Quién manda en cada ajuste automático y qué decidió"), command: settings("automation") },
            // Only while there is one: what waits for an answer, where it is given.
            ...(root.pending ? [{ name: qsTr("Ver operación pendiente"), icon: "history", aliases: qsTr("espera deshacer contexto escena decidir"), description: root.pending.text, command: root.pending.page ? settings(root.pending.page) : surface("desktopWidgets") }] : []),
            { name: qsTr("Diagnóstico de Cortetsu"), icon: "monitor_heart", aliases: qsTr("consumo memoria lento estado"), description: qsTr("Qué gasta el escritorio y qué falla"), command: ipc("hardwarePage", "show", "system") },
            { name: qsTr("Escenas"), icon: "space_dashboard", aliases: qsTr("probar escena escritorio widgets guardar distribución"), description: qsTr("Guarda el escritorio y tráelo de vuelta"), command: settings("background") },
            { name: qsTr("Tareas"), icon: "checklist", aliases: qsTr("pendientes agenda hoy"), description: qsTr("Tus tareas en el Centro de Integraciones"), command: ["center", "tasks"],
                needs: "tasks" },
            { name: qsTr("Ajustes"), icon: "settings", description: qsTr("Abre los ajustes de Cortetsu"), command: surface("settings") },
            { name: qsTr("Hardware"), icon: "memory", description: qsTr("Rendimiento, sensores, energía y procesos"), command: surface("hardware") },
            { name: qsTr("Pantallas"), icon: "monitor", aliases: qsTr("monitor resolución escala frecuencia proyector"), description: qsTr("Resolución, escala y posición de los monitores"), command: surface("displayManager") },
            { name: qsTr("Teclados"), icon: "keyboard", description: qsTr("Distribuciones y atajos"), command: surface("keyboards") },
            { name: qsTr("Buscar archivos"), icon: "folder_open", description: qsTr("Por nombre, en tu carpeta personal (índice de plocate)"), command: ["autocomplete", "files"] },
            { name: qsTr("Proyectos recientes"), icon: "code", aliases: qsTr("reanudar retomar proyecto carpeta código"), description: qsTr("De VS Code y JetBrains, con el editor que los abre"), command: ["autocomplete", "proy"] },
            { name: qsTr("Sesiones de tmux"), icon: "terminal", description: qsTr("Va a la terminal que tiene cada una, o abre una"), command: ["autocomplete", "tmux"] },
            { name: qsTr("Editar el escritorio"), icon: "widgets", aliases: qsTr("escena widget"), description: qsTr("Añadir, mover y quitar widgets"), command: surface("desktopWidgets") },
            { name: qsTr("Hoja de atajos"), icon: "keyboard_command_key", description: qsTr("Todas las combinaciones, con búsqueda (SUPER+F1)"), command: surface("cheatsheet") },
            { name: qsTr("Hablar con Claude"), icon: "forum", description: qsTr("Una conversación rápida, sin abrir la aplicación (SUPER+Y)"), command: surface("claude") },
            { name: qsTr("Portapapeles"), icon: "content_paste", description: qsTr("Historial del portapapeles"), command: surface("clipboard") },
            { name: qsTr("Calendario"), icon: "calendar_month", description: qsTr("Calendario y pomodoro"), command: surface("calendar") },
            { name: qsTr("Vista general"), icon: "overview", description: qsTr("Todas las ventanas y espacios de trabajo"), command: surface("overview") },
            { name: qsTr("No molestar"), icon: "do_not_disturb_on", description: qsTr("Activa o desactiva las notificaciones"), command: ["cortetsu-notifications", "dnd", "toggle"] },
            { name: qsTr("Limpiar notificaciones"), icon: "clear_all", description: qsTr("Descarta todas las notificaciones"), command: ["cortetsu-notifications", "clear"] },
            { name: qsTr("Mantener despierto"), icon: "coffee", description: qsTr("Impide que la pantalla se apague o se bloquee"), command: ipc("keepAwake", "toggle") },
            { name: qsTr("Recargar Cortetsu"), icon: "refresh", description: qsTr("Recarga el shell sin cerrar las ventanas"), command: ["cortetsu", "shell", "reload"] },
            { name: qsTr("Recargar Hyprland"), icon: "sync", description: qsTr("Vuelve a leer la configuración y los atajos"), command: ["hyprctl", "reload"] }
        ];
    }
    useFuzzy: CortetsuConfig.useFuzzyActions

    Variants {
        id: variants

        // Built-ins first, then the user's own. User entries inherited from
        // the upstream defaults that Cortetsu cannot run (caelestia CLI,
        // light/dark switch) are dropped instead of listed as dead rows, and
        // a user entry with a built-in's name replaces nothing: built-ins win.
        model: {
            const builtinNames = root.builtins.map(a => a.name);
            const user = CortetsuConfig.actions.filter(a => (a.enabled ?? true)
                && (CortetsuConfig.enableDangerousActions || !(a.dangerous ?? false))
                && !["caelestia", "setMode"].includes(a.command?.[0])
                && !builtinNames.includes(a.name));
            // One entry per context; the active one reads as its way back.
            const contexts = CortetsuContexts.contexts.map(c => CortetsuContexts.activeId === c.id
                ? { name: qsTr("Salir de %1").arg(c.name), icon: c.icon, description: qsTr("Desactiva el contexto y restaura los ajustes anteriores"), command: ["context", c.id] }
                : { name: qsTr("Contexto: %1").arg(c.name), icon: c.icon, description: c.summary || qsTr("Activa este contexto"), command: ["context", c.id] });
            const scenes = DesktopScenes.scenes.map(scene => (
                { name: qsTr("Escena: %1").arg(scene.label), icon: "space_dashboard", description: qsTr("Pruébala en el escritorio antes de quedarte con ella"), command: ["scene", scene.id] }));
            // A row that only opens a switched-off provider's mode goes with it.
            const offered = action => action.command?.[0] !== "autocomplete"
                || Providers.on(CortetsuConfig.launcherProvidersOff, Providers.modeFor(`${action.command[1]} `, ""));
            const internal = [...root.builtins, ...contexts, ...scenes].filter(offered).map(action => Object.assign({}, action, {
                paletteAllowed: !(action.command[0] === "autocomplete" && action.command[1] === "paleta")
            }));
            return [...internal, ...user.filter(offered).map(action => Object.assign({}, action, { paletteAllowed: false }))];
        }

        Action {}
    }

    component Action: QtObject {
        required property var modelData
        readonly property string name: modelData.name ?? qsTr("Sin nombre")
        // Sleep actions are named modes, not programs; logind decides
        // whether they can run here.
        readonly property string sleepMode: ["suspend", "hibernate", "suspendThenHibernate"].includes(command[0] ?? "")
            ? command[0] : ""
        // Light/dark actions inherited from the upstream defaults never get
        // here: the model above drops every "setMode" entry (no Cortetsu
        // command switches the mode of the current scheme).
        // An action that cannot run stays in the list and says what it needs.
        // Asked here and not in the model: a battery that is found a moment
        // after the start would build every action again.
        readonly property string needs: modelData.needs === "battery" && !CortetsuPower.hasBattery ? qsTr("Este equipo no tiene batería o no informa de ella")
            : modelData.needs === "tasks" && !CortetsuConfig.integrationEnabled("INT-PROD-02") ? qsTr("Está apagado en Ajustes → Integraciones") : ""
        readonly property bool available: needs === "" && (!sleepMode || CortetsuSession.available(sleepMode))
        readonly property bool disabled: !available
        readonly property string aliases: modelData.aliases ?? ""
        readonly property string summary: modelData.description ?? qsTr("Sin descripción")
        readonly property string desc: !available ? needs || CortetsuSession.reason(sleepMode)
            : root.armed === name ? qsTr("Intro otra vez para hacerlo · %1").arg(command.join(" ")) : summary
        readonly property string icon: modelData.icon ?? "help_outline"
        readonly property list<string> command: modelData.command ?? []
        readonly property bool enabled: modelData.enabled ?? true
        readonly property bool paletteAllowed: modelData.paletteAllowed === true
        readonly property bool dangerous: modelData.dangerous ?? false

        function onClicked(list: AppList): void {
            if (command.length === 0 || !available)
                return;
            // What cannot be taken back is reviewed first.
            if (dangerous && root.armed !== name) {
                root.armed = name;
                return;
            }
            root.armed = "";

            if (command[0] === "autocomplete" && command.length > 1) {
                list.search.text = `${CortetsuConfig.actionPrefix}${command[1]} `;
            } else if (["orbital-steam", "orbital-favorites"].includes(command[0])) {
                list.screenState.launcher = false;
                Orbital.requestSteam("", command[0] === "orbital-favorites");
                WallpaperController.openActive();
            } else if (command[0] === "center" && command.length > 1) {
                list.screenState.launcher = false;
                CortetsuShellState.openCenter(command[1]);
            } else if (command[0] === "settings" && command.length > 1) {
                list.screenState.launcher = false;
                Settings.SettingsController.select(command[1]);
                OverlayPolicy.open(CortetsuShellState.allStates(), list.screenState, "settings");
            } else if (command[0] === "scene" && command.length > 1) {
                list.screenState.launcher = false;
                if (DesktopScenes.preview(command[1]))
                    OverlayPolicy.open(CortetsuShellState.allStates(), list.screenState, "desktopWidgets");
            } else if (command[0] === "context" && command.length > 1) {
                list.screenState.launcher = false;
                CortetsuContexts.toggle(command[1]);
            } else if (sleepMode) {
                list.screenState.launcher = false;
                CortetsuSession.request(sleepMode);
            } else {
                list.screenState.launcher = false;
                CortetsuProcessLauncher.launchPersistent(command, "", name);
            }
        }
    }
}
