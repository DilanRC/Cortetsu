.pragma library

// Hyprland prints addresses as "0x55d0...", Quickshell exposes them without
// the prefix. Both forms must land on the same key.
function addressKey(address) {
    return String(address ?? "").replace(/^0x/i, "").toLowerCase();
}

// Parses `hyprctl -j clients` into an object keyed by address. Returns null
// when the answer is unusable, so the caller can tell that from "no windows".
function liveAddresses(raw) {
    let clients = null;
    try {
        clients = JSON.parse(raw);
    } catch (_) {}
    if (!Array.isArray(clients))
        return null;
    const live = {};
    for (const client of clients) {
        const key = addressKey(client?.address);
        if (key)
            live[key] = true;
    }
    return live;
}

// Without a list yet, every window counts as open.
function isLive(live, address) {
    return !live || live[addressKey(address)] === true;
}

// UMB-03/HMIN-02: what focusing a window takes. `live` is liveAddresses() (null
// = not known yet, every window counts as open), `client` a Quickshell
// toplevel and `focusedWsId` the focused workspace's id. Returns null when
// there is nothing to focus (closed, no address); otherwise
// { address, workspace } where `workspace` is the id, or the name of a
// special workspace, to select first, or null when the window is already on
// the focused one (re-selecting it would bounce with workspace_back_and_forth).
function focusPlan(live, client, focusedWsId) {
    const address = client?.lastIpcObject?.address ?? "";
    if (address === "" || !isLive(live, address))
        return null;
    const ws = client?.workspace;
    if (!ws)
        return { address, workspace: null };
    const special = typeof ws.name === "string" && ws.name.startsWith("special:");
    if (special)
        return { address, workspace: ws.name };
    return { address, workspace: ws.id === focusedWsId ? null : ws.id };
}

// Urgency follows Hyprland's raw events: `urgent>>ADDRESS` sets it,
// `activewindowv2>>ADDRESS` (the window took focus) and `closewindow>>ADDRESS`
// clear it. Returns the same object when nothing changes, so a binding on it
// does not fire for every focus change.
function urgentAfter(urgent, name, data) {
    if (name !== "urgent" && name !== "activewindowv2" && name !== "closewindow")
        return urgent;
    var key = addressKey(String(data ?? "").split(",")[0]);
    if (!key)
        return urgent;
    if (name === "urgent")
        return urgent[key] === true ? urgent : Object.assign({}, urgent, { [key]: true });
    if ((name === "activewindowv2" || name === "closewindow") && urgent[key] === true) {
        var next = Object.assign({}, urgent);
        delete next[key];
        return next;
    }
    return urgent;
}

function isUrgent(urgent, address) {
    return !!urgent && urgent[addressKey(address)] === true;
}

// Focus recency kept by the shell: addresses (addressKey form), the focused
// window first. `lastIpcObject.focusHistoryID` only refreshes with a
// `j/clients` probe, which focus events do not trigger, so it goes stale
// between two focus changes. The returned array is the same one when the
// window is already first.
function touchRecency(order, address, limit) {
    var key = addressKey(address);
    if (!key || order[0] === key)
        return order;
    return [key].concat(order.filter(function (entry) { return entry !== key; })).slice(0, limit || 256);
}

// 0 for the most recently focused window, -1 when the shell never saw it focused.
function recencyOf(order, address) {
    return order.indexOf(addressKey(address));
}

// XWAY-01: which protocol a window speaks, as Hyprland reports it.
// "unknown" when the field is absent, never a guess.
function protocolOf(ipc) {
    const value = ipc?.xwayland;
    return value === true ? "xwayland" : value === false ? "wayland" : "unknown";
}

// Hyprland's [w, h]; null when either side is not a positive integer.
function sizeOf(ipc) {
    const size = ipc?.size;
    return Array.isArray(size) && size.length === 2 && size.every(v => Number.isInteger(v) && v > 0)
        ? { width: size[0], height: size[1] } : null;
}
