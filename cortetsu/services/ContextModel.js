.pragma library
.import "../theme/ThemeProfiles.js" as Profiles

// Contexts: named sets of existing settings that are applied together and
// undone together. This file is pure: it validates, plans and merges. The
// singleton CortetsuContexts applies the plan through each setting's own
// owner (CortetsuConfig, Notifs, GameMode, PowerProfiles, Orbital).

// Every setting a context may touch, with its validator. Anything else in a
// context or an imported file is dropped. `domain` names the automation
// coordinator domain that already owns the resource: while that domain is
// enabled the context leaves it alone, so there is never a second authority.
var KEYS = {
    themeId: { kind: "enum", values: Profiles.ids },
    reducedMotion: { kind: "bool" },
    transparencyEnabled: { kind: "bool" },
    visualiserEnabled: { kind: "bool" },
    toastNowPlaying: { kind: "bool" },
    notificationPrivate: { kind: "bool" },
    suppressNotificationsInFullscreen: { kind: "bool" },
    "bottomHub.windowPreviews": { kind: "bool" },
    "bottomHub.windowThumbnails": { kind: "bool" },
    "bottomHub.spacing": { kind: "enum", values: ["compact", "standard", "airy"] },
    "dashboard.showMedia": { kind: "bool" },
    "dashboard.showWeather": { kind: "bool" },
    "dashboard.showPerformance": { kind: "bool" },
    dashboardResourceUpdateInterval: { kind: "int", min: 500, max: 10000 },
    dnd: { kind: "bool", effect: true, domain: "notifications" },
    gameMode: { kind: "bool", effect: true, domain: "gamemode" },
    powerProfile: { kind: "enum", values: ["power-saver", "balanced", "performance"], effect: true, domain: "power" },
    orbitalHold: { kind: "bool", effect: true }
};

// The theme goes first: selecting a theme loads that theme's own motion and
// transparency, which the context's values must then override.
var ORDER = ["themeId"].concat(Object.keys(KEYS).filter(function (k) { return k !== "themeId"; }));

var BUILTIN = [
    { id: "normal", builtin: true, name: "Normal", icon: "desktop_windows",
      summary: "Restaura los ajustes que modificó el contexto anterior", settings: {} },
    { id: "university", builtin: true, name: "Universidad", icon: "school",
      summary: "Menos distracciones: sin visualizador ni avisos de lo que suena",
      settings: { visualiserEnabled: false, toastNowPlaying: false, suppressNotificationsInFullscreen: true,
                  "dashboard.showMedia": false, "dashboard.showWeather": true } },
    { id: "development", builtin: true, name: "Desarrollo", icon: "code",
      summary: "Vistas previas de ventanas y métricas del sistema a mano",
      settings: { "bottomHub.windowPreviews": true, "bottomHub.windowThumbnails": true,
                  "dashboard.showPerformance": true, toastNowPlaying: false } },
    { id: "gaming", builtin: true, name: "Gaming", icon: "sports_esports",
      summary: "Máximo rendimiento con el cargador, modo juego, No molestar y fondos animados en pausa",
      settings: { powerProfile: "performance", gameMode: true, dnd: true, orbitalHold: true, visualiserEnabled: false,
                  "bottomHub.windowThumbnails": false, "bottomHub.spacing": "compact" } },
    { id: "presentation", builtin: true, name: "Presentación", icon: "present_to_all",
      summary: "Pausa los fondos animados, silencia los avisos y oculta su contenido y el del portapapeles",
      settings: { dnd: true, notificationPrivate: true, orbitalHold: true, toastNowPlaying: false, reducedMotion: true,
                  "bottomHub.windowPreviews": false, "bottomHub.windowThumbnails": false } },
    { id: "focus", builtin: true, name: "Concentración", icon: "center_focus_strong",
      summary: "Silencia los avisos y oculta los paneles de clima y multimedia",
      settings: { dnd: true, toastNowPlaying: false, visualiserEnabled: false,
                  "dashboard.showMedia": false, "dashboard.showWeather": false } },
    { id: "battery", builtin: true, name: "Batería", icon: "battery_saver",
      summary: "Ahorro de energía y menos trabajo en segundo plano; el tema no cambia",
      settings: { powerProfile: "power-saver", orbitalHold: true, visualiserEnabled: false,
                  "bottomHub.windowThumbnails": false, dashboardResourceUpdateInterval: 5000 } }
];

function validValue(key, value) {
    var spec = KEYS[key];
    if (!spec)
        return false;
    if (spec.kind === "bool")
        return typeof value === "boolean";
    if (spec.kind === "enum")
        return spec.values.indexOf(value) >= 0;
    if (spec.kind === "int")
        return Number.isInteger(value) && value >= spec.min && value <= spec.max;
    return false;
}

function cleanSettings(raw) {
    var out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return out;
    for (var key in raw)
        if (validValue(key, raw[key]))
            out[key] = raw[key];
    return out;
}

// A context read from disk or an import. Returns null when it is not one.
function clean(raw, id) {
    if (!raw || typeof raw !== "object")
        return null;
    var name = typeof raw.name === "string" ? raw.name.trim().slice(0, 48) : "";
    if (name.length === 0)
        return null;
    return {
        id: id,
        builtin: false,
        name: name,
        icon: typeof raw.icon === "string" && /^[a-z0-9_]{1,40}$/.test(raw.icon) ? raw.icon : "tune",
        summary: typeof raw.summary === "string" ? raw.summary.slice(0, 120) : "",
        settings: cleanSettings(raw.settings),
        // A scene of this machine (DesktopScenes); an export leaves it out.
        scene: typeof raw.scene === "string" && /^scene-[0-9a-z]{4,32}$/.test(raw.scene) ? raw.scene : "",
        // The name of an output of this machine; it does not travel either.
        output: typeof raw.output === "string" && /^[A-Za-z0-9_.:-]{0,200}$/.test(raw.output) ? raw.output : ""
    };
}

function cleanAutomation(raw) {
    return {
        gaming: raw?.gaming === true,
        battery: raw?.battery === true,
        steamIds: [...new Set((Array.isArray(raw?.steamIds) ? raw.steamIds : [])
            .filter(id => typeof id === "string" && /^[1-9][0-9]{0,11}$/.test(id)))].slice(0, 32)
    };
}

function automaticContext(rules, fullscreenSteamIds, onBattery) {
    if (rules.gaming && fullscreenSteamIds.some(id => !rules.steamIds.length || rules.steamIds.includes(id)))
        return "gaming";
    return rules.battery && onBattery ? "battery" : "";
}

function cleanWallpaperProfiles(raw) {
    var out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return out;
    for (const monitor of Object.keys(raw).slice(0, 16)) {
        const name = raw[monitor];
        if (/^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(monitor) && typeof name === "string"
                && name.trim().length > 0 && name.length <= 80)
            out[monitor] = name;
    }
    return out;
}

function emptyState() {
    return { version: 1, custom: [], active: "", applied: {}, restore: {}, skipped: [], scene: null, output: null, leaving: null, going: "", leftover: null,
        automation: cleanAutomation(null), automatic: false, manualOverride: false,
        wallpaperProfiles: {}, wallpaperOverrides: [], wallpaperRevision: 0 };
}

// The state file. An unknown version or a broken file starts empty without
// being overwritten until the user changes something (see the singleton).
function parseState(text) {
    var data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (!data || data.version !== 1)
        return null;
    var state = emptyState();
    var seen = {};
    (Array.isArray(data.custom) ? data.custom : []).slice(0, 32).forEach(function (raw) {
        var id = raw && typeof raw.id === "string" && /^custom-[0-9a-z]{1,16}$/.test(raw.id) ? raw.id : "";
        var context = id && !seen[id] ? clean(raw, id) : null;
        if (context) {
            seen[id] = true;
            state.custom.push(context);
        }
    });
    state.active = typeof data.active === "string" ? data.active : "";
    state.scene = state.active ? cleanScene(data.scene) : null;
    state.output = state.active ? cleanOutput(data.output) : null;
    state.leaving = cleanLeaving(data.leaving);
    state.going = typeof data.going === "string" && /^[a-z0-9-]{1,32}$/.test(data.going) ? data.going : "";
    state.leftover = cleanLeftover(data.leftover);
    state.automation = cleanAutomation(data.automation);
    state.automatic = state.active !== "" && data.automatic === true;
    state.manualOverride = data.manualOverride === true;
    if (data.wallpaperProfiles && typeof data.wallpaperProfiles === "object") {
        for (const context of BUILTIN.concat(state.custom)) {
            const profiles = cleanWallpaperProfiles(data.wallpaperProfiles[context.id]);
            if (Object.keys(profiles).length)
                state.wallpaperProfiles[context.id] = profiles;
        }
    }
    if (Number.isInteger(data.wallpaperRevision) && data.wallpaperRevision >= 0 && data.wallpaperRevision < 2147483647)
        state.wallpaperRevision = data.wallpaperRevision;
    if (Array.isArray(data.wallpaperOverrides)) {
        const assigned = state.wallpaperProfiles[state.active] ?? {};
        state.wallpaperOverrides = [...new Set(data.wallpaperOverrides.filter(monitor =>
            typeof monitor === "string" && Object.prototype.hasOwnProperty.call(assigned, monitor)))];
    }
    state.applied = cleanSettings(data.applied);
    // The restore snapshot holds what was there before; it is validated the
    // same way, so a hand-edited file cannot smuggle another key in.
    state.restore = cleanSettings(data.restore);
    state.skipped = Array.isArray(data.skipped) ? data.skipped.filter(function (k) { return !!KEYS[k]; }) : [];
    return state;
}

function newId(custom) {
    var n = 1;
    var taken = {};
    custom.forEach(function (c) { taken[c.id] = true; });
    while (taken["custom-" + n.toString(36)])
        n++;
    return "custom-" + n.toString(36);
}

// What a context needs to give back a scene and an output after a restart:
// the step of DesktopScenes, which checks it again before using it, and the
// names of two outputs. An older generation leaves both out when it saves.
function cleanScene(raw) {
    return raw && typeof raw === "object" && typeof raw.id === "string" && Array.isArray(raw.widgets) && Array.isArray(raw.hub) && JSON.stringify(raw).length <= 65536 ? raw : null;
}
function cleanOutput(raw) {
    var name = function (v) { return typeof v === "string" && /^[A-Za-z0-9_.:-]{1,200}$/.test(v); };
    return raw && name(raw.before) && name(raw.after) ? { before: raw.before, after: raw.after } : null;
}

// What the context that left still has to take back: it goes on being known
// until its owner says it is done. null when there is nothing.
function cleanLeaving(raw) {
    var out = { scene: cleanScene(raw && raw.scene), output: cleanOutput(raw && raw.output) };
    return out.scene || out.output ? out : null;
}

// What a context had changed when an older generation let go of it without
// knowing (CarryOver.js). It stays as it is until somebody says.
function cleanLeftover(raw) {
    if (!raw || typeof raw !== "object" || typeof raw.id !== "string")
        return null;
    var out = { id: raw.id, applied: {}, restore: cleanSettings(raw.restore) }, applied = cleanSettings(raw.applied);
    Object.keys(applied).forEach(function (key) {
        if (!KEYS[key].effect && key in out.restore)
            out.applied[key] = applied[key];
    });
    return Object.keys(out.applied).length ? out : null;
}

// How an activation went, in words. `state` is Reading.js's; `touched`:
// somebody changed one of its settings since.
function situation(state, touched) {
    return state === "sent" || state === "accepted" ? "Pendiente de confirmación" : state === "failed" ? "No se pudo aplicar"
        : state === "partial" ? "Aplicado en parte" : touched ? "Modificado fuera de Cortetsu" : "Aplicado";
}

// One setting, the scene or the output of the active context, in words.
function standing(state) {
    return ({ unapplied: "Sin aplicar", applied: "Aplicado", unsaved: "Falta guardar", conflict: "En conflicto" })[state] || "";
}

// What activating `settings` changes, given `current` values and the set of
// coordinator domains that are enabled. Keys already at the wanted value are
// left out of the restore snapshot so deactivating never touches them.
function plan(settings, current, ownedDomains) {
    var apply = {};
    var restore = {};
    var skipped = [];
    ORDER.forEach(function (key) {
        if (!(key in settings))
            return;
        var spec = KEYS[key];
        if (spec.domain && ownedDomains.indexOf(spec.domain) >= 0) {
            skipped.push(key);
            return;
        }
        if (current[key] === settings[key])
            return;
        apply[key] = settings[key];
        if (current[key] !== undefined)
            restore[key] = current[key];
    });
    return { apply: apply, restore: restore, skipped: skipped };
}

// What deactivating puts back: only the keys that still hold the value the
// context set. A setting the user changed while the context was active is
// the user's and stays as it is.
function undo(applied, restore, current) {
    var out = {};
    ORDER.forEach(function (key) {
        if (key in restore && key in applied && current[key] === applied[key])
            out[key] = restore[key];
    });
    return out;
}

function describe(key) {
    var labels = {
        themeId: "Tema", reducedMotion: "Reducir movimiento", transparencyEnabled: "Transparencia",
        visualiserEnabled: "Visualizador", toastNowPlaying: "Aviso de lo que suena", notificationPrivate: "Modo privado",
        suppressNotificationsInFullscreen: "Ocultar avisos en pantalla completa",
        "bottomHub.windowPreviews": "Vistas previas de ventanas", "bottomHub.windowThumbnails": "Miniaturas de ventanas", "bottomHub.spacing": "Separación del Hub",
        "dashboard.showMedia": "Multimedia en el dashboard", "dashboard.showWeather": "Clima en el dashboard",
        "dashboard.showPerformance": "Métricas en el dashboard", dashboardResourceUpdateInterval: "Muestreo del dashboard",
        dnd: "No molestar", gameMode: "Modo juego", powerProfile: "Perfil de energía", orbitalHold: "Pausar fondos animados",
        scene: "Escena", output: "Salida de audio"
    };
    return labels[key] || key;
}

function exportText(context) {
    return JSON.stringify({ kind: "cortetsu-context", version: 1, name: context.name, icon: context.icon,
                            summary: context.summary, settings: cleanSettings(context.settings) }, null, 2) + "\n";
}

function importText(text, custom) {
    var data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (!data || data.kind !== "cortetsu-context" || data.version !== 1)
        return null;
    return clean(Object.assign({}, data, { scene: "", output: "" }), newId(custom));
}
