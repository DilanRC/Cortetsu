.pragma library

// The policy of the automatic wallpaper rotation, without any side effect:
// which intervals exist, when a rotation is due, why it waits, and which image
// comes next. CortetsuWallpapers feeds it the state and applies the answer
// through the same path as a manual change.

const INTERVALS = [
    { id: "off", seconds: 0, label: "Apagada" },
    { id: "15m", seconds: 900, label: "Cada 15 minutos" },
    { id: "30m", seconds: 1800, label: "Cada 30 minutos" },
    { id: "1h", seconds: 3600, label: "Cada hora" },
    { id: "3h", seconds: 10800, label: "Cada 3 horas" },
    { id: "1d", seconds: 86400, label: "Una vez al día" }
];
const MAX_PLAYED = 5000;
const CLOCK_SLACK = 60;

// Lookups by path in O(1). A plain object, not a Set: the QML engine's Set
// costs about 30 microseconds an entry (20 000 images took 1.3 s), an object
// about 0.3.
function lookup(paths) {
    const map = Object.create(null);
    for (let i = 0; i < paths.length; i++)
        map[paths[i]] = true;
    return map;
}
const IMAGE = /\.(jpe?g|png|webp|tiff?|gif)$/i;

function intervalSeconds(id) {
    const found = INTERVALS.find(item => item.id === id);
    return found ? found.seconds : 0;
}

// A preference that is not one of the intervals is "off", never a guess.
function sanitiseInterval(id) {
    return INTERVALS.some(item => item.id === id) ? id : "off";
}

// What rotation.json held: the images already shown in this round and when
// the last rotation happened. Anything else is an empty state.
function sanitiseState(raw) {
    let data = raw;
    if (typeof raw === "string") {
        try { data = JSON.parse(raw); } catch (error) { data = null; }
    }
    const played = [];
    const seen = Object.create(null);
    if (data && Array.isArray(data.played)) {
        for (let i = 0; i < data.played.length && played.length < MAX_PLAYED; i++) {
            const path = data.played[i];
            if (typeof path === "string" && path.length > 0 && !seen[path]) {
                seen[path] = true;
                played.push(path);
            }
        }
    }
    const last = data && Number.isFinite(data.last) && data.last > 0 ? Math.floor(data.last) : 0;
    return { played, last };
}

// `last` of 0 means no rotation yet: the clock starts when the setting is
// switched on (see arm), so it never rotates the instant it is enabled.
function due(state, nowSec, intervalSec) {
    if (!(intervalSec > 0) || !(state.last > 0))
        return false;
    // A clock that went back a lot would otherwise freeze the rotation for
    // hours; a small step back (NTP, a manual nudge) is not a reason to change.
    if (nowSec < state.last)
        return state.last - nowSec >= CLOCK_SLACK;
    return nowSec - state.last >= intervalSec;
}

function arm(state, nowSec) {
    return state.last > 0 ? state : { played: state.played, last: Math.floor(nowSec) };
}

// Why the rotation waits ("" when it may go). The order is the order of
// importance for the person reading it in Settings.
function pauseReason(context) {
    if (context.disabled)
        return "Fondo desactivado";
    if (context.locked)
        return "Escritorio bloqueado";
    if (context.gameMode)
        return "Modo juego activo";
    if (context.fullscreen)
        return "Pantalla completa";
    if (context.animated)
        return "Fondo animado activo";
    if (context.weather)
        return "Fondo según el clima activo";
    if (context.applying)
        return "Aplicando otro fondo";
    return "";
}

function isImage(path) {
    return typeof path === "string" && IMAGE.test(path);
}

// The pool a rotation draws from: images of the wallpaper folder, without the
// weather folder (it belongs to the weather rule), in a stable order.
function pool(paths, wallsdir) {
    const weather = wallsdir ? String(wallsdir).replace(/\/+$/, "") + "/clima/" : "";
    const out = [];
    const seen = Object.create(null);
    for (let i = 0; i < (paths?.length ?? 0); i++) {
        const path = paths[i];
        if (isImage(path) && !(weather && path.startsWith(weather)) && !seen[path]) {
            seen[path] = true;
            out.push(path);
        }
    }
    return out.sort();
}

// The path `cortetsu-wallpaper-select` writes is a realpath. When the wallpaper
// folder is reached through a symlinked directory (`wallsdir`), the scan lists
// it under that name while path.txt holds the real one; this maps the first
// to the second so both compare equal. Without a known real folder it is the
// path as it is.
function canonical(path, wallsdir, wallsReal) {
    const from = String(wallsdir ?? "").replace(/\/+$/, "");
    const to = String(wallsReal ?? "").replace(/\/+$/, "");
    const text = String(path ?? "");
    if (!from || !to || from === to)
        return text;
    return text === from || text.startsWith(from + "/") ? to + text.slice(from.length) : text;
}

// The next image from a ready `pool` (see pool()): random, never one already
// shown in this round, never the current one. When the round is exhausted a
// new one starts (the current image still excluded). Returns null when there
// is nothing else to show.
// `played` of the answer is the state to persist.
function pick(all, played, current, random) {
    const seen = lookup(played);
    const inPool = lookup(all);
    if (current)
        seen[current] = true;
    let remaining = all.filter(path => !seen[path]);
    let fresh = false;
    if (remaining.length === 0) {
        fresh = true;
        remaining = all.filter(path => path !== current);
    }
    if (remaining.length === 0)
        return null;
    const raw = typeof random === "function" ? random() : Math.random();
    const index = Math.min(remaining.length - 1, Math.max(0, Math.floor(raw * remaining.length)));
    const path = remaining[index];
    const kept = fresh ? [] : played.filter(item => inPool[item] === true);
    if (current && inPool[current] === true && !kept.includes(current))
        kept.push(current);
    kept.push(path);
    return { path, played: kept.slice(-MAX_PLAYED) };
}

// "3 de 40 en esta ronda" for Settings.
function progress(all, played) {
    const inPool = lookup(all);
    return { seen: played.filter(path => inPool[path] === true).length, total: all.length };
}
