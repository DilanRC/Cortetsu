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
    if (data && Array.isArray(data.played)) {
        for (let i = 0; i < data.played.length && played.length < MAX_PLAYED; i++) {
            const path = data.played[i];
            if (typeof path === "string" && path.length > 0 && !played.includes(path))
                played.push(path);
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
    // A clock that went back would otherwise freeze the rotation for hours.
    if (nowSec < state.last)
        return true;
    return nowSec - state.last >= intervalSec;
}

function arm(state, nowSec) {
    return state.last > 0 ? state : { played: state.played, last: Math.floor(nowSec) };
}

// Why the rotation waits ("" when it may go). The order is the order of
// importance for the person reading it in Settings.
function pauseReason(context) {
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
    const weather = wallsdir ? wallsdir + "/clima/" : "";
    const out = [];
    for (let i = 0; i < (paths?.length ?? 0); i++) {
        const path = paths[i];
        if (isImage(path) && !(weather && path.startsWith(weather)) && !out.includes(path))
            out.push(path);
    }
    return out.sort();
}

// The next image: random, never one already shown in this round, never the
// current one. When the round is exhausted a new one starts (the current image
// still excluded). Returns null when there is nothing else to show.
// `played` of the answer is the state to persist.
function pick(candidates, played, current, random) {
    const all = pool(candidates, "");
    const round = new Set(played);
    if (current)
        round.add(current);
    let remaining = all.filter(path => !round.has(path));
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
    const kept = fresh ? [] : played.filter(item => all.includes(item));
    if (current && all.includes(current) && !kept.includes(current))
        kept.push(current);
    kept.push(path);
    return { path, played: kept.slice(-MAX_PLAYED) };
}

// "3 de 40 en esta ronda" for Settings.
function progress(candidates, played) {
    const all = pool(candidates, "");
    const seen = played.filter(path => all.includes(path)).length;
    return { seen, total: all.length };
}
