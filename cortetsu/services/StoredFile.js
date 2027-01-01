.pragma library
// What a file of the user's is worth before anyone writes over it. Pure: the
// disk is GuardedFile.qml's, and each domain (SceneModel.js, RuleModel.js)
// says what an entry is. Nothing here holds or returns the text of an entry.

// Only these let an ordinary change reach the file. In the rest it stays as it
// is, and what could be read of it is shown.
var WRITABLE = ["ok", "failed"];

function open(text, schema) {
    if (!String(text === undefined || text === null ? "" : text).trim())
        return { state: "empty", reason: "empty", data: null };
    var data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return { state: "broken", reason: "json", data: null };
    }
    if (!data || typeof data !== "object" || Array.isArray(data))
        return { state: "broken", reason: "root", data: null };
    // Every version of Cortetsu has written a whole number from 1 up.
    if (typeof data.schema !== "number" || Math.floor(data.schema) !== data.schema || data.schema < 1)
        return { state: "broken", reason: "schema", data: null };
    if (data.schema > schema)
        return { state: "future", reason: "future", data: null };
    return { state: "ok", reason: "", data: data };
}

// Whether everything `raw` says is still in `out`. What `out` adds is a default
// the file did not have. A number may be rounded, no more.
function kept(raw, out) {
    if (typeof raw === "number" && typeof out === "number")
        return Math.abs(raw - out) <= 0.5;
    if (raw === null || typeof raw !== "object")
        return raw === out;
    if (!out || typeof out !== "object" || Array.isArray(raw) !== Array.isArray(out))
        return false;
    if (Array.isArray(raw) && raw.length !== out.length)
        return false;
    return Object.keys(raw).every(function (key) { return Object.prototype.hasOwnProperty.call(out, key) && kept(raw[key], out[key]); });
}

// What the root says that this version has no name for, to give it back as it
// came. It is never read nor run, and never leaves this machine.
function rest(data, known) {
    var out = {};
    Object.keys(data).forEach(function (key) {
        // JSON may carry this one; written in an object it would be lost.
        if (known.indexOf(key) < 0 && key !== "__proto__")
            out[key] = data[key];
    });
    return out;
}

// notes: [{ at, reason }], by position and never by name.
function result(state, reason, notes) {
    var omitted = notes.filter(function (n) { return n.reason !== "adjusted"; }).length;
    return { state: state === "ok" && notes.length > 0 ? "partial" : state, reason: reason, omitted: omitted, adjusted: notes.length - omitted, notes: notes };
}

// How the name of what is put beside the file starts: `scenes.recuperada-20261231-104500`.
function beside(path, word, when) {
    var two = function (n) { return (n < 10 ? "0" : "") + n; };
    return path.replace(/\.json$/, "") + "." + word + "-" + when.getFullYear() + two(when.getMonth() + 1) + two(when.getDate())
        + "-" + two(when.getHours()) + two(when.getMinutes()) + two(when.getSeconds());
}
