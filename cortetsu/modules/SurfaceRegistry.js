.pragma library

// Canonical inventory of the per-screen surface flags. Every flag list in the
// shell is derived from this table. ScreenState and CortetsuScreenState still
// declare one QML property per flag (QML cannot generate properties), and
// test-cortetsu-surface-registry.py fails if either drifts from this table.
//
// kind:
//   retained   first-party surface, one for the seat. An overlay hosted by
//              RetainedSurfacesHost unless it is a `window`: full input
//              mask, OnDemand keyboard, scrim, closed as a group by Escape,
//              focus-grab clear and fullscreen.
//   transient  upstream drawer or panel owned by ContentWindow and its hosts.
//   chrome     bar reveal state; reset with the session, never opened or
//              closed by the overlay policy and not writable through setFlag.
// exclusive     opening any first-party surface closes it (OverlayPolicy).
// ownsKeyboard  while open, the screen's drawer window requests keyboard focus
//               and the overlay layer (CortetsuScreenState derived flags).
// fullscreenGuard  shortcuts and `drawers toggle` do not open it while the
//                  focused workspace is fullscreen (closing still works).
// previewable      may open as a hover or drag preview without taking focus
//                  or closing an exclusive surface on another monitor.
// window        a normal window of the desktop (SettingsHost and
//               SurfaceWindowsHost): opening it closes the overlays, but no
//               other surface closes it.
// pinnable      an overlay that can be left open as a window of its own.
//
// Opening, closing and toggling go through CortetsuOverlayPolicy.open, close
// and toggle for every caller.
//
// The order is the closing order used by OverlayPolicy.closeOtherPanels.
const surfaces = Object.freeze([
    { name: "launcher", kind: "transient", exclusive: true, ownsKeyboard: true, fullscreenGuard: true, previewable: true },
    { name: "session", kind: "transient", exclusive: true, ownsKeyboard: true, fullscreenGuard: true, previewable: true },
    { name: "dashboard", kind: "transient", exclusive: true, ownsKeyboard: false, fullscreenGuard: true, previewable: true },
    { name: "settings", kind: "transient", exclusive: true, ownsKeyboard: false, fullscreenGuard: true, window: true },
    { name: "sidebar", kind: "transient", exclusive: true, ownsKeyboard: false, fullscreenGuard: true },
    { name: "overview", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false },
    { name: "calendar", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false },
    { name: "wallpaperManager", kind: "retained", exclusive: true, ownsKeyboard: false, fullscreenGuard: false, window: true },
    { name: "clipboard", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false },
    { name: "hardware", kind: "retained", exclusive: true, ownsKeyboard: false, fullscreenGuard: false, window: true },
    { name: "center", kind: "retained", exclusive: true, ownsKeyboard: false, fullscreenGuard: false, window: true },
    { name: "displayManager", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false },
    { name: "keyboards", kind: "retained", exclusive: true, ownsKeyboard: false, fullscreenGuard: false, window: true },
    { name: "cheatsheet", kind: "retained", exclusive: true, ownsKeyboard: false, fullscreenGuard: false, window: true },
    { name: "claude", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false, pinnable: true },
    { name: "desktopWidgets", kind: "retained", exclusive: true, ownsKeyboard: true, fullscreenGuard: false },
    // The explicit OSD is interactive and handles Escape. Compact volume and
    // brightness feedback is hosted separately and never requests keyboard.
    { name: "osd", kind: "transient", exclusive: false, ownsKeyboard: true, fullscreenGuard: true },
    { name: "bar", kind: "chrome", exclusive: false, ownsKeyboard: false, fullscreenGuard: false }
].map(entry => Object.freeze(entry)));

function namesWhere(predicate) {
    return Object.freeze(surfaces.filter(predicate).map(entry => entry.name));
}

const names = namesWhere(() => true);
const retained = namesWhere(entry => entry.kind === "retained");
const transient = namesWhere(entry => entry.kind === "transient");
const exclusive = namesWhere(entry => entry.exclusive);
// The overlays and drawers another surface closes when it opens.
const yielding = namesWhere(entry => entry.exclusive && !entry.window);
const overlays = namesWhere(entry => entry.kind === "retained" && !entry.window);
const windows = namesWhere(entry => entry.window);
const pinnable = namesWhere(entry => entry.pinnable);
const keyboardOwners = namesWhere(entry => entry.ownsKeyboard);
const fullscreenGuarded = namesWhere(entry => entry.fullscreenGuard);
const previewable = namesWhere(entry => entry.previewable);

function find(name) {
    return surfaces.find(entry => entry.name === name) ?? null;
}

function isKnown(name) {
    return find(name) !== null;
}

function isRetained(name) {
    return find(name)?.kind === "retained";
}

// Flags a caller may write through CortetsuScreenState.setFlag.
function isSettable(name) {
    const kind = find(name)?.kind;
    return kind === "retained" || kind === "transient";
}

function isFullscreenGuarded(name) {
    return find(name)?.fullscreenGuard === true;
}

function isPreviewable(name) {
    return find(name)?.previewable === true;
}

function isWindow(name) {
    return find(name)?.window === true;
}

function isPinnable(name) {
    return find(name)?.pinnable === true;
}

function anyOpen(state, flags) {
    return !!state && flags.some(flag => !!state[flag]);
}

// ---- Visual variants (QML Next, phase 3) -----------------------------------
//
// A component that can be drawn in more than one way lists its variants here.
// Every variant reads the same state, owners, configuration and tokens; only
// the chosen one is built. A component enters this table only when its
// variants differ for real, not to keep an old look around.
//
// preferences.json keeps the choices as
//     variants: { schema: VARIANT_SCHEMA, choices: { <component>: <variant> } }
// Choosing the fallback in Settings removes the entry, so the component
// follows the default; a stored entry that names a known variant is kept as
// it is, even when it equals the fallback, so changing a fallback never
// rewrites an explicit choice (and an older build still reads it).
// sanitiseVariants reads any stored form: the current one, the flat map of
// schema 0, or a newer schema it does not know, which falls back to every
// default and is handed back untouched (`foreign`) so a downgrade does not erase it.
const VARIANT_SCHEMA = 1;

const components = Object.freeze([
    // The transient volume, brightness, microphone, profile and media
    // reading (osd/MiniReading.qml; placed by osd/MiniPlacement.js).
    //   capsule   wide pill at the top or bottom centre (osd.position)
    //   floating  narrow upright slab at the right edge, centred
    //   minimal   small pill, icon and amount, filled by the level; at the
    //             centre of an edge or in a corner (osd.position)
    // OSD 2.0 (2026-12-14, Dilan's choice): the floating slab is the default,
    // so the reading no longer sits at the top centre.
    { name: "miniOsd", fallback: "floating", variants: Object.freeze(["capsule", "floating", "minimal"]) },
    // Alt+Tab (SwitcherController.qml).
    //   strip  «Tejido»: a card per window with a capture of it
    //   icons  «Clásico»: app icons in rows and the selected title, no capture
    { name: "switcher", fallback: "strip", variants: Object.freeze(["strip", "icons"]) },
    // The notification popups (notifications/Notification.qml, one card in
    // two densities; the history keeps the full card).
    //   standard  title, sender, message, picture and actions
    //   compact   two lines; the rest when opened, hovered or focused (a
    //             critical one is always the full card)
    { name: "notifications", fallback: "standard", variants: Object.freeze(["standard", "compact"]) },
    // The Hub's density (HubMetrics.js; CortetsuBottomHubView and its
    // segments, one set of islands in two sizes).
    //   standard  controls of 42-44 px, a two-line clock
    //   compact   36 px controls, a one-line clock: 14 px less of the edge
    { name: "bar", fallback: "standard", variants: Object.freeze(["standard", "compact"]) },
    // The Hub's shape (CortetsuBottomHubView, CortetsuIsland).
    //   islands  each group on its own floating island
    //   band     one continuous band along the edge, the groups inside it
    { name: "hub", fallback: "islands", variants: Object.freeze(["islands", "band"]) },
    // The launcher (launcher/Content.qml, one view in two layouts).
    //   standard  grid, categories and, on wide screens, both side columns
    //   classic   one narrow column: the search and a list, favourites first
    { name: "launcher", fallback: "standard", variants: Object.freeze(["standard", "classic"]) },
    // The lock screen (lock/LockCard.qml, one card; PAM and the release are
    // the surface's and do not change with it).
    //   standard  «Escena»: sky, mark, clock, music, notices and usage cards
    //   classic   «Clásico»: a large clock, the user and the password
    { name: "lock", fallback: "standard", variants: Object.freeze(["standard", "classic"]) }
].map(entry => Object.freeze(entry)));

// The components that have variants (a `const` is not visible to QML).
function variantComponentNames() {
    return components.map(entry => entry.name);
}

function component(name) {
    return components.find(entry => entry.name === name) ?? null;
}

function variantsOf(name) {
    return component(name)?.variants ?? Object.freeze([]);
}

function fallbackOf(name) {
    return component(name)?.fallback ?? "";
}

function isVariant(name, variant) {
    return variantsOf(name).indexOf(variant) >= 0;
}

// The variant `choices` gives `name`, or its fallback when the choice is
// missing or no longer offered.
function variantFor(choices, name) {
    const chosen = choices && typeof choices === "object" ? choices[name] : undefined;
    return isVariant(name, chosen) ? chosen : fallbackOf(name);
}

function cleanChoices(raw) {
    const out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return out;
    for (const { name } of components) {
        const value = raw[name];
        if (isVariant(name, value))
            out[name] = value;
    }
    return out;
}

// What the same schema says and this version cannot draw: a variant or a
// component retired, or not here yet. The fallback shows meanwhile, and the
// words go back to disk until somebody chooses again for that component.
function unknownChoices(raw) {
    const out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return out;
    const word = /^[A-Za-z][A-Za-z0-9_-]{0,47}$/;
    for (const name of Object.keys(raw).slice(0, 64))
        if (word.test(name) && typeof raw[name] === "string" && word.test(raw[name]) && !isVariant(name, raw[name]))
            out[name] = raw[name];
    return out;
}

// { choices, foreign, unknown }: `foreign` is the stored value when it comes
// from a newer schema (to be written back as it was), otherwise null.
function sanitiseVariants(raw) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return { choices: {}, foreign: null, unknown: {} };
    if (raw.schema === undefined)
        return { choices: cleanChoices(raw), foreign: null, unknown: unknownChoices(raw) };
    if (raw.schema === VARIANT_SCHEMA)
        return { choices: cleanChoices(raw.choices), foreign: null, unknown: unknownChoices(raw.choices) };
    return { choices: {}, foreign: raw, unknown: {} };
}

function serialiseVariants(choices, foreign, unknown) {
    return foreign ?? { schema: VARIANT_SCHEMA, choices: Object.assign({}, unknown ?? {}, cleanChoices(choices)) };
}
