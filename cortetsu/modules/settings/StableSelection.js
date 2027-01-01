.pragma library
// Which row of a list that changes by itself is selected. By who it is, never
// by where it is: networks change places with every reading of their signal.
// Tested in cortetsu/tests/test-stable-selection.node.js.

// keys: the rows there are, in order; key and at: the one selected and where it
// was. One that goes away leaves the selection to the row that takes its place.
// With no rows there is nobody to leave it to, and it waits.
function settle(keys, key, at) {
    var now = keys.indexOf(key);
    if (now >= 0)
        return { key: key, at: now };
    if (keys.length === 0)
        return { key: key, at: at };
    now = key === "" ? 0 : Math.min(Math.max(0, at), keys.length - 1);
    return { key: keys[now], at: now };
}
