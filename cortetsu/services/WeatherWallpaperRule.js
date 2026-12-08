.pragma library

// INT-PERS-03: which folder under <wallpapers>/clima matches the sky.
// WMO weather codes as Open-Meteo reports them; night picks "<sky>-noche"
// first and falls back to the daytime folder.
function sky(code) {
    if (code === null || code === undefined || code === "") return "";
    const c = Number(code);
    if (!Number.isFinite(c)) return "";
    if (c === 0 || c === 1) return "despejado";
    if (c === 2 || c === 3) return "nublado";
    if (c === 45 || c === 48) return "niebla";
    if (c >= 95) return "tormenta";
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "nieve";
    if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "lluvia";
    return "";
}

function folders(code, isDay) {
    const name = sky(code);
    if (!name) return [];
    // Open-Meteo sends is_day as 0/1; unknown counts as day.
    return isDay !== undefined && isDay !== null && !Number(isDay) ? [name + "-noche", name] : [name];
}

// A random image from the first folder that has any, never the current one
// when another is available. `paths` are absolute; `root` may end in /.
function pick(paths, root, code, isDay, current, random) {
    for (const folder of folders(code, isDay)) {
        const prefix = String(root).replace(/\/+$/, "") + "/clima/" + folder + "/";
        const inside = paths.filter(p => p.startsWith(prefix) && p.indexOf("/", prefix.length) < 0);
        if (inside.length === 0) continue;
        const others = inside.length > 1 ? inside.filter(p => p !== current) : inside;
        return others[Math.min(others.length - 1, Math.floor((random ?? Math.random)() * others.length))];
    }
    return "";
}
