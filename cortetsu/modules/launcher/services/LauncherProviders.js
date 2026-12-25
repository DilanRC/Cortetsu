.pragma library

// The launcher's optional search providers. The order is the one of the
// palette's sections and of the quick commands beside the grid; the default
// reproduces both as they were before providers could be changed.
var ids = Object.freeze(["wallpapers", "actions", "calc", "files", "emoji", "schemes", "pages", "windows", "apps"]);

// First word after the action prefix → the provider that owns the mode.
// `caso` (text-case transforms) is one more command, so it follows "actions".
// ">proy" (recent projects) hangs from "files": a new id would need its own
// row in Ajustes and in the saved order, and both are local file lookups.
// ">tmux" hangs from "windows": a session is one more thing that is open.
var modes = Object.freeze({ wallpaper: "wallpapers", calc: "calc", caso: "actions", files: "files", proy: "files", tmux: "windows", emoji: "emoji", scheme: "schemes", variant: "schemes" });

function known(list) {
    var result = [];
    for (var i = 0; i < (list ? list.length : 0); i++) {
        if (ids.indexOf(list[i]) >= 0 && result.indexOf(list[i]) < 0)
            result.push(list[i]);
    }
    return result;
}

// A saved order with every provider once: unknown ids drop, missing ones
// follow in their default order.
function order(saved) {
    var result = known(saved);
    return result.concat(ids.filter(function (id) { return result.indexOf(id) < 0; }));
}

function on(off, id) {
    return !off || off.indexOf(id) < 0;
}

function moved(saved, id, step) {
    var result = order(saved);
    var from = result.indexOf(id);
    var to = from + step;
    if (from < 0 || to < 0 || to >= result.length)
        return result;
    result.splice(from, 1);
    result.splice(to, 0, id);
    return result;
}

function sorted(items, saved, idOf) {
    var rank = order(saved);
    return items.map(function (item, index) { return { item: item, index: index }; })
        .sort(function (a, b) { return rank.indexOf(idOf(a.item)) - rank.indexOf(idOf(b.item)) || a.index - b.index; })
        .map(function (entry) { return entry.item; });
}

// The provider whose prefix mode `text` is in, or "".
function modeFor(text, prefix) {
    if (!text.startsWith(prefix))
        return "";
    var match = /^(\w+) /.exec(text.slice(prefix.length));
    return match && modes.hasOwnProperty(match[1]) ? modes[match[1]] : "";
}

// Whether the provider that would answer `text` is switched off. After the
// prefix, what is not a mode nor the palette is the list of actions.
function blocked(text, prefix, off) {
    var mode = modeFor(text, prefix);
    if (mode)
        return !on(off, mode);
    return text.startsWith(prefix) && !text.startsWith(prefix + "paleta ") && !on(off, "actions");
}
