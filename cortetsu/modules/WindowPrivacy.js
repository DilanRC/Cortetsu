.pragma library

// Private applications (CortetsuConfig.privateApps, window classes): Hyprland
// paints their windows black for whoever captures the screen, Cortetsu too.
// Asking for one brings back a refusal in English, so no preview asks.
function isPrivate(windowClass, hidden) {
    return Array.from(hidden || []).indexOf(windowClass) >= 0;
}

// What a preview of `client` may capture: its window, or nothing.
function source(client, hidden) {
    var window = client ? client.wayland : null;
    return window && !isPrivate(window.appId, hidden) ? window : null;
}

// Classes a file may hold: text on one line, once each.
function sanitise(list) {
    if (!Array.isArray(list))
        return [];
    return list.filter(function (value, index) {
        return typeof value === "string" && value.length > 0 && value.length <= 200
            && !/[\x00-\x1f\x7f]/.test(value) && list.indexOf(value) === index;
    });
}
