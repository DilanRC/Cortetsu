.pragma library

.import "OverviewStyle.js" as OverviewStyle

// Per-screen exceptions to global preferences. A screen is keyed by what it
// is (model and serial), not by the port it is plugged into, so plugging a
// monitor into another port, or unplugging and plugging it back, finds the
// same exceptions. A key with no exception inherits the global value.
//
// preferences.json: screens = { "<key>": { label, name, overrides: { path: value } } }
// `name` is the last connector seen, for the list of screens not connected.

// The settings a screen may override. Each one is read per screen by the
// component that draws it (Overview, Hub).
var SCOPED = [
    "overview.maxColumns",
    "overview.cardSize",
    "overview.previews",
    "overview.scope",
    "bottomHub.spacing",
    "workspacesShown"
];

var HUB_SPACING = ["compact", "standard", "airy"];

function keyFor(screen) {
    if (!screen)
        return "";
    var model = String(screen.model || "").trim();
    var serial = String(screen.serialNumber || "").trim();
    var identity = (model + " " + serial).trim();
    return identity.length > 0 ? identity : String(screen.name || "");
}

function clean(path, value) {
    if (SCOPED.indexOf(path) < 0)
        return undefined;
    if (path.indexOf("overview.") === 0)
        return OverviewStyle.clean(path.slice(9), value);
    if (path === "bottomHub.spacing")
        return HUB_SPACING.indexOf(value) >= 0 ? value : undefined;
    if (path === "workspacesShown")
        return typeof value === "number" && isFinite(value) ? Math.max(1, Math.min(20, Math.round(value))) : undefined;
    return undefined;
}

function sanitise(screens) {
    var out = {};
    if (!screens || typeof screens !== "object" || Array.isArray(screens))
        return out;
    for (var key in screens) {
        var entry = screens[key];
        if (typeof key !== "string" || key.length === 0 || key.length > 200 || !entry || typeof entry !== "object")
            continue;
        var overrides = {};
        var source = entry.overrides && typeof entry.overrides === "object" ? entry.overrides : {};
        for (var path in source) {
            var value = clean(path, source[path]);
            if (value !== undefined)
                overrides[path] = value;
        }
        if (Object.keys(overrides).length === 0)
            continue;
        out[key] = {
            label: typeof entry.label === "string" ? entry.label.slice(0, 120) : key,
            name: typeof entry.name === "string" ? entry.name.slice(0, 64) : "",
            overrides: overrides
        };
    }
    return out;
}

function override(screens, key, path) {
    var entry = screens ? screens[key] : undefined;
    return entry && entry.overrides ? entry.overrides[path] : undefined;
}

function withOverride(screens, screen, path, value) {
    var key = keyFor(screen);
    var cleaned = clean(path, value);
    if (!key || cleaned === undefined)
        return screens;
    var out = Object.assign({}, screens);
    var entry = Object.assign({ label: key, name: "" }, out[key] || {});
    entry.label = String(screen.model || "").trim() || String(screen.name || key);
    entry.name = String(screen.name || "");
    entry.overrides = Object.assign({}, entry.overrides || {});
    entry.overrides[path] = cleaned;
    out[key] = entry;
    return out;
}

function withoutOverride(screens, key, path) {
    if (!screens || !screens[key])
        return screens;
    var out = Object.assign({}, screens);
    var entry = Object.assign({}, out[key]);
    entry.overrides = Object.assign({}, entry.overrides);
    delete entry.overrides[path];
    if (Object.keys(entry.overrides).length === 0)
        delete out[key];
    else
        out[key] = entry;
    return out;
}

function withoutScreen(screens, key) {
    var out = Object.assign({}, screens);
    delete out[key];
    return out;
}
