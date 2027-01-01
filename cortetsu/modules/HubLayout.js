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
// island, the tray, the rail, the workspaces that are not the one in use, the
// four system controls and the clock. Those wait behind «Más»; the preferences
// do not change. The launcher, the workspace in use, «Más» (Settings is in it),
// the bell, what is being recorded and the session never fold.
// `sizes`: { mode, status, apps, tray, media, more, spaces, controls, day }
// along the edge, 0 for a part that is not there. The last three are what mode
// and status give back. `spare` is what is left over; negative when not even
// the rest fits: some 340 px (docs/BOTTOM-HUB.md).
function folded(room, sizes, gap, pairGap) {
    var out = [];
    var joined = function (lengths, air) {
        var shown = lengths.filter(function (l) { return l > 0; });
        return shown.reduce(function (sum, l) { return sum + l; }, 0) + air * Math.max(0, shown.length - 1);
    };
    var size = function (part) { return out.indexOf(part) >= 0 ? 0 : sizes[part]; };
    var spare = function () {
        var less = function (part) { return out.indexOf(part) >= 0 ? sizes[part] : 0; };
        return room - joined([joined([sizes.mode - less("spaces"), size("media")], pairGap), size("apps"),
            joined([out.length ? sizes.more : 0, size("tray"), sizes.status - less("controls") - less("day")], pairGap)], gap);
    };
    ["media", "tray", "apps", "spaces", "controls", "day"].forEach(function (part) {
        if (spare() < 0 && sizes[part] > 0)
            out.push(part);
    });
    return { parts: out, spare: spare() };
}
