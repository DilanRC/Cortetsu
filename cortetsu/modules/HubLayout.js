.pragma library
// The Hub's islands: which three groups there are, their order, and the parts
// that can be hidden. Preferences keep both as text and scenes as lists
// (ScreenPrefs.js, desktop/SceneModel.js); what is valid is said only here.

var GROUPS = ["core", "apps", "system"];
var PARTS = ["mode", "apps", "tray", "status", "media"];

// The three groups, each once, or null.
function order(list) {
    return Array.isArray(list) && list.length === 3 && GROUPS.every(function (g) { return list.indexOf(g) >= 0; }) ? list.slice() : null;
}

// Known parts, each once and always in the same order. Without «mode» and
// «status» the Hub would have no way back to Settings: «status» stays.
function hidden(list) {
    var parts = PARTS.filter(function (p) { return Array.isArray(list) && list.indexOf(p) >= 0; });
    return parts.indexOf("mode") >= 0 ? parts.filter(function (p) { return p !== "status"; }) : parts;
}
