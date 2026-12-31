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

// What a Hub `room` long has no place for, in the order it goes: the media
// island, the tray, the rail. Those wait behind «Más»; the preferences do not
// change, and the way to Settings (mode, status) never folds.
// `sizes`: { mode, status, apps, tray, media, more } along the edge, 0 for a
// part that is not there. `spare` is what is left over; negative when not even
// the rest fits.
// ponytail: a lateral Hub of some 540 px (1080p at 2x) is shorter than mode
// and status together. Fold workspaces too if a screen like that appears.
function folded(room, sizes, gap, pairGap) {
    var out = [];
    var joined = function (lengths, air) {
        var shown = lengths.filter(function (l) { return l > 0; });
        return shown.reduce(function (sum, l) { return sum + l; }, 0) + air * Math.max(0, shown.length - 1);
    };
    var size = function (part) { return out.indexOf(part) >= 0 ? 0 : sizes[part]; };
    var spare = function () {
        return room - joined([joined([sizes.mode, size("media")], pairGap), size("apps"),
            joined([out.length ? sizes.more : 0, size("tray"), sizes.status], pairGap)], gap);
    };
    ["media", "tray", "apps"].forEach(function (part) {
        if (spare() < 0 && sizes[part] > 0)
            out.push(part);
    });
    return { parts: out, spare: spare() };
}
