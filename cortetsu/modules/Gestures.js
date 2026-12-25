.pragma library

// What each touchpad gesture does. preferences.json keeps only what the user
// changed (`gestures`, by "fingers:direction") and the touchpad numbers
// (`touchpad`); dotfiles/home/.config/hypr/hyprland.lua applies both over
// variables.lua. DEFAULTS and TOUCHPAD mirror variables.lua and NATIVE the
// table in hyprland/gestures.lua: test-cortetsu-gestures.py fails if they
// drift apart.

var FINGERS = [3, 4, 5];

// Continuous directions follow the fingers and take the place of the two
// one-way directions they cover: Hyprland rejects both at once.
var COVERS = {
    horizontal: ["left", "right"],
    pinch: ["pinchin", "pinchout"]
};
var DIRECTIONS = ["horizontal", "left", "right", "up", "down", "pinch", "pinchin", "pinchout"];

var DEFAULTS = {
    "3:up": "special",
    "3:down": "specialClose",
    "4:horizontal": "workspace",
    "4:down": "surface:session"
};

// Hyprland runs these itself; every other action reaches the shell as the
// global shortcut "cortetsu:gesture-<fingers>-<direction>", which refuses
// them while the session is locked.
var NATIVE = ["workspace", "special", "specialClose", "zoom"];
// The only actions a continuous direction can follow.
var CONTINUOUS = { horizontal: ["workspace"], pinch: ["zoom"] };

var SHELL = [
    "surface:launcher", "surface:overview", "surface:dashboard", "surface:sidebar", "surface:osd",
    "surface:session", "surface:settings", "surface:hardware", "surface:clipboard", "surface:calendar",
    "window:close", "window:fullscreen", "window:maximize", "window:float",
    "media:playPause", "media:next", "media:previous",
    "capture:area", "capture:record", "dnd", "lock"
];

var TOUCHPAD = { naturalScroll: true, scrollFactor: 0.3, tapToClick: true, disableWhileTyping: true, swipeDistance: 700 };
// [min, max, step]
var LIMITS = { scrollFactor: [0.1, 2, 0.05], swipeDistance: [200, 1200, 50] };

function parse(key) {
    var match = /^(\d):([a-z]+)$/.exec(String(key));
    if (!match || FINGERS.indexOf(Number(match[1])) < 0 || DIRECTIONS.indexOf(match[2]) < 0)
        return null;
    return { fingers: Number(match[1]), direction: match[2] };
}

function validApp(id) {
    return /^[\w.\-]{1,200}$/.test(id);
}

// "none" switches a default off.
function validAction(direction, action) {
    if (action === "none")
        return true;
    if (typeof action !== "string")
        return false;
    if (CONTINUOUS[direction])
        return CONTINUOUS[direction].indexOf(action) >= 0;
    if (action === "special" || action === "specialClose" || SHELL.indexOf(action) >= 0)
        return true;
    return action.indexOf("app:") === 0 && validApp(action.slice(4));
}

// Known gestures with valid actions; what equals the default is dropped, so a
// later change of the default reaches whoever never touched it.
function sanitise(overrides) {
    var out = {};
    if (!overrides || typeof overrides !== "object" || Array.isArray(overrides))
        return out;
    for (var key in overrides) {
        var gesture = parse(key);
        var action = overrides[key];
        if (gesture && validAction(gesture.direction, action) && action !== (DEFAULTS[key] || "none"))
            out[key] = action;
    }
    return out;
}

function action(overrides, key) {
    return (overrides && overrides[key]) || DEFAULTS[key] || "none";
}

function withAction(overrides, key, next) {
    var out = Object.assign({}, overrides);
    out[key] = next;
    return sanitise(out);
}

// Every gesture that does something, without the ones a continuous direction
// covers: [{ key, fingers, direction, action, native }].
function active(overrides) {
    var out = [];
    FINGERS.forEach(function(fingers) {
        DIRECTIONS.forEach(function(direction) {
            var key = fingers + ":" + direction;
            var value = action(overrides, key);
            if (value !== "none" && !coveredBy(overrides, fingers, direction))
                out.push({ key: key, fingers: fingers, direction: direction, action: value, native: NATIVE.indexOf(value) >= 0 });
        });
    });
    return out;
}

// The continuous direction in use that leaves this one without effect, or "".
function coveredBy(overrides, fingers, direction) {
    for (var wide in COVERS)
        if (COVERS[wide].indexOf(direction) >= 0 && action(overrides, fingers + ":" + wide) !== "none")
            return wide;
    return "";
}

function sanitiseTouchpad(values) {
    var out = {};
    if (!values || typeof values !== "object" || Array.isArray(values))
        return out;
    for (var key in TOUCHPAD) {
        var value = values[key];
        if (typeof value !== typeof TOUCHPAD[key] || value !== value)
            continue;
        var limit = LIMITS[key];
        if (limit)
            value = Math.max(limit[0], Math.min(limit[1], Math.round(Math.round(value / limit[2]) * limit[2] * 100) / 100));
        if (value !== TOUCHPAD[key])
            out[key] = value;
    }
    return out;
}

function touchpad(values, key) {
    return values && values[key] !== undefined ? values[key] : TOUCHPAD[key];
}

// /proc/bus/input/devices to the most fingers a touchpad reports, 0 without
// one. The kernel announces each count as a key bit (BTN_TOOL_*).
function touchpadFingers(devices) {
    var most = 0;
    String(devices || "").split(/\n\s*\n/).forEach(function(block) {
        var keys = /^B: KEY=(.*)$/m.exec(block);
        if (!keys || !/^B: PROP=/m.test(block))
            return;
        var words = keys[1].trim().split(/\s+/).reverse();
        var bit = function(n) {
            // 64-bit words do not fit a JS number: read the nibble.
            var word = words[Math.floor(n / 64)] || "0";
            var digit = word[word.length - 1 - Math.floor((n % 64) / 4)] || "0";
            return (parseInt(digit, 16) >> (n % 4)) & 1;
        };
        // BTN_TOOL_FINGER without BTN_TOOL_PEN: a touchpad, not a tablet.
        if (!bit(0x145) || bit(0x140))
            return;
        most = Math.max(most, bit(0x148) ? 5 : bit(0x14f) ? 4 : bit(0x14e) ? 3 : 2);
    });
    return most;
}
