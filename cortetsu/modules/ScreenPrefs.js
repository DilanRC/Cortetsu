.pragma library

.import "OverviewStyle.js" as OverviewStyle
.import "HubAnchor.js" as HubAnchor
.import "SurfaceRegistry.js" as SurfaceRegistry
.import "HubLayout.js" as HubLayout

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
    "bottomHub.anchor",
    "bottomHub.offset",
    "bottomHub.position",
    // The order of the three groups ("core,apps,system") and the parts not
    // shown ("tray,media"), as text: every value here is a scalar.
    "bottomHub.order",
    "bottomHub.hidden",
    "hub.density",
    "hub.shape",
    "workspacesShown",
    // The mini OSD's edge, whether notification popups appear on this
    // screen (each screen draws its own copy), and translucent surfaces.
    "osd.position",
    "notifications.popups",
    "transparencyEnabled",
    // Where the rotation takes this screen's wallpaper from (WallpaperLists.js).
    "wallpaper.list"
];

// The mini OSD's edge, or a corner of it (osd/MiniPlacement.js).
var OSD_POSITIONS = ["top", "bottom", "top-left", "top-right", "bottom-left", "bottom-right"];

// Before ADR-010 the Hub kept its place per connector in three maps of its
// own (bottomHub.anchors / offsets / positions). Each map entry becomes this
// screen-level path the first time its connector is seen.
var HUB_LEGACY = {
    anchors: "bottomHub.anchor",
    offsets: "bottomHub.offset",
    positions: "bottomHub.position"
};

var HUB_SPACING = ["compact", "standard", "airy"];

// The Hub's variants a screen may choose for itself, and the component
// (SurfaceRegistry.js) that says which values exist.
var HUB_VARIANTS = { "hub.density": "bar", "hub.shape": "hub" };

var HUB_PARTS = HubLayout.PARTS;

function cleanOrder(value) {
    var order = HubLayout.order(String(value).split(","));
    return order ? order.join(",") : undefined;
}

function cleanHidden(value) {
    return typeof value === "string" ? HubLayout.hidden(value.split(",")).join(",") : undefined;
}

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
    if (path === "bottomHub.anchor")
        return HubAnchor.valid(value) ? value : undefined;
    if (path === "bottomHub.offset")
        return typeof value === "number" && isFinite(value) && value >= 0 ? Math.min(8192, Math.round(value)) : undefined;
    if (path === "bottomHub.position")
        return typeof value === "number" && isFinite(value) && value >= 0 && value <= 1 ? value : undefined;
    if (path === "bottomHub.order")
        return cleanOrder(value);
    if (path === "bottomHub.hidden")
        return cleanHidden(value);
    if (HUB_VARIANTS[path])
        return SurfaceRegistry.isVariant(HUB_VARIANTS[path], value) ? value : undefined;
    if (path === "workspacesShown")
        return typeof value === "number" && isFinite(value) ? Math.max(1, Math.min(20, Math.round(value))) : undefined;
    if (path === "wallpaper.list")
        return typeof value === "string" && /^((folder|label):.{1,255})?$/.test(value) ? value : undefined;
    if (path === "osd.position")
        return OSD_POSITIONS.indexOf(value) >= 0 ? value : undefined;
    if (path === "notifications.popups" || path === "transparencyEnabled")
        return typeof value === "boolean" ? value : undefined;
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

// Moves the legacy per-connector Hub entries of a connected screen into its
// screen-level exceptions. An exception the screen already has wins over the
// legacy entry, which is dropped either way. Entries of connectors not seen
// stay in their map until that connector appears.
// legacy = { anchors, offsets, positions }; returns { screens, legacy, changed }.
function adoptHubLegacy(screens, screen, legacy) {
    var name = screen ? String(screen.name || "") : "";
    var out = { screens: screens, legacy: {}, changed: false };
    for (var map in HUB_LEGACY)
        out.legacy[map] = legacy && legacy[map] ? legacy[map] : {};
    if (!name || !keyFor(screen))
        return out;
    for (var map2 in HUB_LEGACY) {
        var source = out.legacy[map2];
        if (!Object.prototype.hasOwnProperty.call(source, name))
            continue;
        var path = HUB_LEGACY[map2];
        if (override(out.screens, keyFor(screen), path) === undefined)
            out.screens = withOverride(out.screens, screen, path, source[name]);
        var rest = Object.assign({}, source);
        delete rest[name];
        out.legacy[map2] = rest;
        out.changed = true;
    }
    return out;
}

// The same by the screen's key, for one that may not be connected. `entry`
// ({ label, name }) is what to call it if it had no exceptions left.
function withValue(screens, key, path, value, entry) {
    if (value === undefined || value === null)
        return withoutOverride(screens, key, path);
    var cleaned = clean(path, value);
    if (!key || cleaned === undefined)
        return screens;
    var out = Object.assign({}, screens);
    var was = out[key] || { label: entry && entry.label || key, name: entry && entry.name || "", overrides: {} };
    out[key] = Object.assign({}, was, { overrides: Object.assign({}, was.overrides) });
    out[key].overrides[path] = cleaned;
    return out;
}
