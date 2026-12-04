.pragma library

// What the Overview (SUPER+Tab) lets people choose. preferences.json keeps
// only the keys that differ from DEFAULTS under `overview`; ScreenPrefs.js
// lets a screen override some of them.

var DEFAULTS = {
    // Most cards in one row; fewer windows still use fewer columns.
    maxColumns: 4,
    cardGap: 16,
    // compact | standard | large: scales the widest a card may grow.
    cardSize: "standard",
    // workspace | title | recent
    sort: "workspace",
    // all | monitor | workspace: which windows this screen's overview lists.
    scope: "all",
    // live | snapshot | icon: a moving copy, one frame on open, or none.
    previews: "snapshot",
    // Lift the selected and hovered card.
    hoverLift: true
};

var LIMITS = {
    maxColumns: [1, 6, 1],
    cardGap: [4, 40, 2]
};

var CHOICES = {
    cardSize: ["compact", "standard", "large"],
    sort: ["workspace", "title", "recent"],
    scope: ["all", "monitor", "workspace"],
    previews: ["snapshot", "live", "icon"]
};

var CARD_SCALE = { compact: 0.8, standard: 1, large: 1.25 };

function clean(key, value) {
    if (!(key in DEFAULTS))
        return undefined;
    var d = DEFAULTS[key];
    if (typeof d === "boolean")
        return typeof value === "boolean" ? value : undefined;
    if (typeof d === "string")
        return CHOICES[key].indexOf(value) >= 0 ? value : undefined;
    if (typeof value !== "number" || !isFinite(value))
        return undefined;
    var l = LIMITS[key];
    return Math.max(l[0], Math.min(l[1], Math.round(value / l[2]) * l[2]));
}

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

function withoutKey(overrides, key) {
    var out = Object.assign({}, overrides);
    delete out[key];
    return out;
}
