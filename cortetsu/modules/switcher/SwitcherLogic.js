.pragma library

// Pure logic of the Alt+Tab switcher (docs/SWITCHER.md). It works on plain
// records, never on Quickshell objects, so every rule is testable offline:
//   { address, class, initialClass, title, workspaceId, workspaceName,
//     monitor, pid, focusHistoryID, urgent, audio }
// The key values are Qt's (Qt.Key_*, Qt.*Modifier), stable across Qt 6.

var KEY = {
    escape: 0x01000000, tab: 0x01000001, backtab: 0x01000002,
    enter: 0x01000005, ret: 0x01000004, left: 0x01000012, up: 0x01000013,
    right: 0x01000014, down: 0x01000015, alt: 0x01000023, quoteLeft: 0x60,
    q: 0x51, a: 0x41, z: 0x5a
};
var SHIFT = 0x02000000;
var CONTROL = 0x04000000;
var ALT = 0x08000000;
var META = 0x10000000;
// Wayland scan codes are the evdev code + 8; KEY_GRAVE is 41. The physical key
// left of 1 is the same-app key whatever the layout calls it (latam has `|`).
var SCAN_GRAVE = 49;
var NO_HISTORY = 2147483647;

// Most recently used first. `recency` is the shell's own focus order (0 = the
// focused window, -1 or absent = never seen focused), which is always current;
// those windows come first. The rest follow Hyprland's `focusHistoryID` (the
// value of the last `j/clients` probe) and then the input order, which keeps
// the sort deterministic whatever the engine's sort stability.
function order(records) {
    function rank(record) {
        return Number.isFinite(record.recency) && record.recency >= 0 ? record.recency : NO_HISTORY;
    }
    function history(record) {
        return Number.isFinite(record.focusHistoryID) ? record.focusHistoryID : NO_HISTORY;
    }
    return (records || []).map(function (record, index) {
        return { record: record, index: index };
    }).sort(function (a, b) {
        return rank(a.record) - rank(b.record) || history(a.record) - history(b.record) || a.index - b.index;
    }).map(function (item) { return item.record; });
}

// Alt+Tab selects the previous window; Alt+Shift+Tab, the oldest (the cycle
// backwards from the current one). One window: itself.
function initialIndex(count, backwards) {
    if (count <= 0)
        return -1;
    if (count === 1)
        return 0;
    return backwards ? count - 1 : 1;
}

function step(index, delta, count) {
    if (count <= 0)
        return -1;
    var from = index < 0 ? 0 : index;
    return ((from + delta) % count + count) % count;
}

// The class' last dotted segment is the name people know: org.kde.dolphin is
// dolphin, com.anthropic.Claude is claude.
function appName(record) {
    var cls = String((record && (record.class || record.initialClass)) || "").toLowerCase();
    return cls.split(".").pop();
}

function classKey(record) {
    return String((record && (record.class || record.initialClass)) || "").toLowerCase();
}

function startsWithLetter(record, letter) {
    var wanted = String(letter || "").toLowerCase();
    if (wanted.length !== 1)
        return false;
    return classKey(record).indexOf(wanted) === 0 || appName(record).indexOf(wanted) === 0;
}

// The next window after `index` (cyclic) whose app starts with `letter`;
// -1 when none does, so the caller keeps the selection. The selected window
// itself is the last candidate: a lone match stays selected.
function letterJump(records, index, letter) {
    var count = (records || []).length;
    for (var offset = 1; offset <= count; ++offset) {
        var candidate = ((index + offset) % count + count) % count;
        if (startsWithLetter(records[candidate], letter))
            return candidate;
    }
    return -1;
}

// Alt+`: the next (delta 1) or previous window of the selected one's class.
function sameApp(records, index, delta) {
    var count = (records || []).length;
    if (index < 0 || index >= count)
        return index;
    var wanted = classKey(records[index]);
    var direction = delta < 0 ? -1 : 1;
    for (var offset = 1; offset < count; ++offset) {
        var candidate = ((index + direction * offset) % count + count) % count;
        if (classKey(records[candidate]) === wanted)
            return candidate;
    }
    return index;
}

// After closing `removed`: the list without it and the selection that stays
// valid. Closing the selected window selects the one that took its place (the
// last one when it was the last); closing an earlier one keeps the same window
// selected. Empty list: -1.
function afterClose(records, index, removed) {
    var list = (records || []).slice();
    if (removed < 0 || removed >= list.length)
        return { records: list, index: index };
    list.splice(removed, 1);
    if (list.length === 0)
        return { records: list, index: -1 };
    var next = index;
    if (removed < index)
        next = index - 1;
    return { records: list, index: Math.max(0, Math.min(next, list.length - 1)) };
}

// Without the windows that closed by themselves; the chosen one, if it was one
// of them, gives its place to the next. `alive(record)` tells.
function withoutGone(records, index, alive) {
    var state = { records: records || [], index: index };
    for (var i = state.records.length - 1; i >= 0; --i)
        if (!alive(state.records[i]))
            state = afterClose(state.records, state.index, i);
    return state;
}

// The workspace badge of a card: its number, S for a special workspace.
function workspaceBadge(record) {
    var name = String((record && record.workspaceName) || "");
    return name.indexOf("special:") === 0 ? "S" : String((record && record.workspaceId) || "");
}

// Moving a window to another workspace only changes its record.
function withWorkspace(records, index, workspaceId, monitor) {
    return (records || []).map(function (record, position) {
        if (position !== index)
            return record;
        var changed = Object.assign({}, record, { workspaceId: workspaceId, workspaceName: String(workspaceId) });
        if (monitor)
            changed.monitor = monitor;
        return changed;
    });
}

// What Hyprland really did with a move the badge already showed: each record
// takes the workspace and monitor of the live window with the same address
// (`live`: { address, workspaceId, workspaceName, monitor } of the listed
// windows). A window that is gone, or not in `live`, keeps its record. The
// same array comes back when nothing differs, so a binding on it stays quiet.
function reconcileWorkspace(records, live) {
    if (!records)
        return [];
    var byAddress = {};
    (live || []).forEach(function (window) { byAddress[addressKey(window.address)] = window; });
    var changed = false;
    var next = records.map(function (record) {
        var real = byAddress[addressKey(record.address)];
        if (!real || (real.workspaceId === record.workspaceId && real.workspaceName === record.workspaceName
                && (!real.monitor || real.monitor === record.monitor)))
            return record;
        changed = true;
        var fixed = Object.assign({}, record, { workspaceId: real.workspaceId, workspaceName: real.workspaceName });
        if (real.monitor)
            fixed.monitor = real.monitor;
        return fixed;
    });
    return changed ? next : records;
}

function addressKey(address) {
    return String(address === undefined || address === null ? "" : address).replace(/^0x/i, "").toLowerCase();
}

// Does this window play sound? `streams` are plain { pid, binary } taken from
// the PipeWire playback streams. The process id is exact; the binary name is a
// fallback for apps whose window and audio process differ in id (a launcher
// script, flatpak): it equals the window class ignoring case. Known limit:
// browsers play from a separate audio process whose pid and binary match no
// window, so they only match through the binary fallback when it happens to be
// the class (firefox does, chromium-based ones usually do not).
function matchAudio(streams, record) {
    var pid = Number(record && record.pid);
    var names = [classKey(record), String((record && record.initialClass) || "").toLowerCase(), appName(record)]
        .filter(function (name) { return name.length > 0; });
    return (streams || []).some(function (stream) {
        var streamPid = Number(stream && stream.pid);
        if (Number.isFinite(pid) && pid > 0 && Number.isFinite(streamPid) && streamPid === pid)
            return true;
        var binary = String((stream && stream.binary) || "").toLowerCase();
        return binary.length > 0 && names.indexOf(binary) >= 0;
    });
}

// One key while the switcher is up. `scan` is KeyEvent.nativeScanCode and
// `text` KeyEvent.text. Returns { type, ... }:
//   release          Alt let go: confirm
//   commit / cancel
//   step             delta +1 / -1
//   sameApp          delta +1 / -1
//   close            close the selected window
//   move             workspace: send the selected window there
//   letter           letter to jump to
//   altGone          any other key without Alt: Alt is no longer held, confirm
//   none
function keyAction(key, modifiers, text, scan) {
    if (key === KEY.alt)
        return { type: "release" };
    if (key === KEY.escape)
        return { type: "cancel" };
    if (key === KEY.enter || key === KEY.ret)
        return { type: "commit" };
    var alt = (modifiers & ALT) !== 0;
    if (!alt)
        return { type: "altGone" };
    if (modifiers & (CONTROL | META))
        return { type: "none" };
    var shift = (modifiers & SHIFT) !== 0;
    if (key === KEY.backtab || (key === KEY.tab && shift))
        return { type: "step", delta: -1 };
    if (key === KEY.tab || key === KEY.right)
        return { type: "step", delta: 1 };
    if (key === KEY.left)
        return { type: "step", delta: -1 };
    // A row in a view drawn in rows; one window in the strip.
    if (key === KEY.down || key === KEY.up)
        return { type: "row", delta: key === KEY.down ? 1 : -1 };
    if (key === KEY.quoteLeft || scan === SCAN_GRAVE)
        return { type: "sameApp", delta: shift ? -1 : 1 };
    if (key === KEY.q)
        return { type: "close" };
    if (key >= 0x30 && key <= 0x39 && !shift)
        return { type: "move", slot: key === 0x30 ? 9 : key - 0x31 };
    var letter = String(text || "").toLowerCase();
    if (/^[a-zà-ÿ]$/.test(letter))
        return { type: "letter", letter: letter };
    if (key >= KEY.a && key <= KEY.z)
        return { type: "letter", letter: String.fromCharCode(key).toLowerCase() };
    return { type: "none" };
}
