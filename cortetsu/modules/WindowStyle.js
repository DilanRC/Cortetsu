.pragma library

// How Hyprland draws windows: gaps, border, corners, opacity, blur, shadow
// and its own animations. preferences.json keeps only what the user changed
// (`windows`), and dotfiles/home/.config/hypr/hyprland.lua applies those keys
// over variables.lua with the same limits. DEFAULTS mirror variables.lua;
// test-cortetsu-window-style.py fails if the two drift apart.

var DEFAULTS = {
    gapsIn: 5,
    gapsOut: 10,
    gapsWorkspaces: 20,
    borderSize: 1,
    rounding: 15,
    opacity: 0.95,
    blurEnabled: true,
    blurSize: 8,
    blurPasses: 2,
    shadowEnabled: true,
    animationsEnabled: true
};

// [min, max, step] for numbers; booleans have no entry.
var LIMITS = {
    gapsIn: [0, 40, 1],
    gapsOut: [0, 60, 1],
    gapsWorkspaces: [0, 100, 1],
    borderSize: [0, 6, 1],
    rounding: [0, 30, 1],
    opacity: [0.6, 1, 0.01],
    blurSize: [1, 20, 1],
    blurPasses: [1, 4, 1]
};

// A value the file may hold, or undefined if it must be dropped.
function clean(key, value) {
    if (!(key in DEFAULTS))
        return undefined;
    if (typeof DEFAULTS[key] === "boolean")
        return typeof value === "boolean" ? value : undefined;
    if (typeof value !== "number" || !isFinite(value))
        return undefined;
    var l = LIMITS[key];
    var stepped = Math.round(value / l[2]) * l[2];
    return Math.max(l[0], Math.min(l[1], Math.round(stepped * 100) / 100));
}

// Known keys with valid values; a value equal to the default is dropped so
// a later change of the default reaches users who never touched it.
function sanitise(overrides) {
    var out = {};
    if (!overrides || typeof overrides !== "object" || Array.isArray(overrides))
        return out;
    for (var key in overrides) {
        var value = clean(key, overrides[key]);
        if (value !== undefined && value !== DEFAULTS[key])
            out[key] = value;
    }
    return out;
}

function value(overrides, key) {
    return overrides && overrides[key] !== undefined ? overrides[key] : DEFAULTS[key];
}

function withValue(overrides, key, next) {
    var out = Object.assign({}, overrides);
    out[key] = next;
    return sanitise(out);
}

// Shell motion multiplies every animation duration; 0.5 to 2 in 0.05 steps.
function cleanMotionScale(value) {
    if (typeof value !== "number" || !isFinite(value))
        return 1;
    return Math.max(0.5, Math.min(2, Math.round(value * 20) / 20));
}
