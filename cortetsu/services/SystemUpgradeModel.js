.pragma library

// The state cortetsu-system-update publishes in /run/cortetsu-update/
// status.json, read defensively: a malformed file is "unknown", never
// "done", and a running state nobody has refreshed for STALE_MS is shown
// as such (the unit may have been killed), never as progress.
const STALE_MS = 30000;
const PHASES = ["sync", "resolve", "download", "verify", "install", "hooks", "check", "done", "failed"];

function parse(text) {
    let data;
    try {
        data = JSON.parse(text);
    } catch (error) {
        return null;
    }
    if (!data || typeof data !== "object" || PHASES.indexOf(data.phase) < 0
            || ["running", "done", "failed"].indexOf(data.state) < 0
            || !Array.isArray(data.packages) || !Number.isFinite(data.percent))
        return null;
    return {
        state: data.state,
        phase: data.phase,
        percent: Math.max(0, Math.min(data.state === "done" ? 100 : 99, Math.floor(data.percent))),
        packages: data.packages.filter(p => p && typeof p.name === "string"),
        download: Number(data.download) || 0,
        bytes: Number(data.bytes) || 0,
        speed: Number(data.speed) || 0,
        step: Array.isArray(data.step) ? data.step : [0, 0],
        current: typeof data.current === "string" ? data.current : "",
        pacnew: Array.isArray(data.pacnew) ? data.pacnew : [],
        reboot: Array.isArray(data.reboot) ? data.reboot : [],
        error: typeof data.error === "string" ? data.error : "",
        updated: Number(data.updated_ms) || 0
    };
}

function stale(status, nowMs) {
    return !!status && status.state === "running" && nowMs - status.updated > STALE_MS;
}

function size(bytes) {
    const value = Number(bytes) || 0;
    if (value >= 1024 * 1024 * 1024)
        return `${(value / (1024 * 1024 * 1024)).toFixed(1)} GiB`;
    if (value >= 1024 * 1024)
        return `${(value / (1024 * 1024)).toFixed(value >= 100 * 1024 * 1024 ? 0 : 1)} MiB`;
    if (value >= 1024)
        return `${Math.round(value / 1024)} KiB`;
    return value > 0 ? `${value} B` : "—";
}

function total(packages) {
    return (packages ?? []).reduce((sum, p) => sum + (Number(p?.size) || 0), 0);
}

// Time left for the download, from the bytes still missing and the speed now:
// "quedan 2 min", or "" while the speed is unknown.
function eta(status) {
    const left = (Number(status?.download) || 0) - (Number(status?.bytes) || 0);
    const speed = Number(status?.speed) || 0;
    if (left <= 0 || speed <= 0)
        return "";
    const seconds = Math.ceil(left / speed);
    if (seconds < 60)
        return `quedan ${seconds} s`;
    const minutes = Math.ceil(seconds / 60);
    if (minutes < 60)
        return `quedan ${minutes} min`;
    return `quedan ${Math.floor(minutes / 60)} h ${minutes % 60} min`;
}
