.pragma library

// The state cortetsu-system-update publishes in /run/cortetsu-update/
// status.json, read defensively: a malformed file is "unknown", never
// "done", and a running state nobody has refreshed for STALE_MS is shown
// as such (the unit may have been killed), never as progress.
const STALE_MS = 30000;
const PHASES = ["sync", "resolve", "download", "verify", "install", "hooks", "check", "aur", "flatpak",
    "done", "failed", "cancelled"];
const STEP_STATES = ["pending", "running", "done", "failed", "skipped", "cancelled"];

function strings(value) {
    return Array.isArray(value) ? value.filter(v => typeof v === "string") : [];
}

function parse(text) {
    let data;
    try {
        data = JSON.parse(text);
    } catch (error) {
        return null;
    }
    if (!data || typeof data !== "object" || PHASES.indexOf(data.phase) < 0
            || ["running", "done", "failed", "cancelled"].indexOf(data.state) < 0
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
        // Errors libalpm reported without failing the transaction (a hook or
        // scriptlet such as mkinitcpio): the upgrade is done but not clean.
        warnings: Array.isArray(data.warnings) ? data.warnings.filter(w => typeof w === "string") : [],
        error: typeof data.error === "string" ? data.error : "",
        updated: Number(data.updated_ms) || 0,
        // Which run this is: Ajustes acts once per finished run.
        started: Number(data.started_ms) || 0,
        // «Actualizar todo»: the repositories, then the AUR and Flatpak.
        mode: data.mode === "all" ? "all" : "repo",
        steps: ["repo", "aur", "flatpak"].reduce((out, key) => {
            const value = data.steps?.[key];
            out[key] = STEP_STATES.indexOf(value) >= 0 ? value : "";
            return out;
        }, {}),
        aur: strings(data.aur),
        relogin: strings(data.relogin),
        log: strings(data.log),
        // A stop is obeyed only before installing and between AUR requests.
        cancellable: data.state === "running" && data.cancellable === true,
        cancelling: data.state === "running" && data.cancelling === true
    };
}

// "Repositorios: hecho · AUR: falló · Flatpak: omitido".
function stepSummary(status) {
    if (!status || status.mode !== "all")
        return "";
    const names = { repo: "Repositorios", aur: "AUR", flatpak: "Flatpak" };
    const words = { pending: "pendiente", running: "en curso", done: "hecho", failed: "falló",
        skipped: "no instalado", cancelled: "cancelado" };
    return ["repo", "aur", "flatpak"].filter(k => status.steps[k] !== "")
        .map(k => `${names[k]}: ${words[status.steps[k]]}`).join(" · ");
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

// pacman.log time, "2026-12-08T01:42:13-0600", as a Date (JS wants -06:00).
function logTime(text) {
    const value = String(text ?? "").replace(/([+-]\d\d)(\d\d)$/, "$1:$2");
    const date = new Date(value);
    return isNaN(date.getTime()) ? null : date;
}

// What started a transaction, from the command pacman.log recorded.
function origin(command) {
    const c = String(command ?? "");
    if (c === "")
        return "Origen desconocido";
    if (c === "Ajustes")
        return "Ajustes";
    if (/ -U /.test(` ${c} `) && /\/(yay|paru)\//.test(c))
        return "AUR";
    if (/ -S\S*y\S*u\b| -y -u\b| -u -y\b/.test(` ${c}`))
        return "Actualización del sistema";
    if (/ -R/.test(` ${c}`))
        return "Eliminación";
    if (/ -U /.test(` ${c} `))
        return "Paquete local";
    if (/ -S/.test(` ${c}`))
        return "Instalación";
    return c;
}

const OPS = [["upgraded", "actualizado", "actualizados"], ["installed", "instalado", "instalados"],
    ["removed", "eliminado", "eliminados"], ["downgraded", "revertido", "revertidos"],
    ["reinstalled", "reinstalado", "reinstalados"]];

// "12 actualizados · 1 instalado".
function changeSummary(changes) {
    const list = changes ?? [];
    return OPS.map(([op, one, many]) => {
        const n = list.filter(c => c?.op === op).length;
        return n === 0 ? "" : `${n} ${n === 1 ? one : many}`;
    }).filter(Boolean).join(" · ") || "Sin cambios de paquetes";
}

// The packages changed since this boot that only a reboot puts to work.
function pendingReboot(transactions, bootMs) {
    const names = (transactions ?? []).filter(t => {
        const end = logTime(t?.finished || t?.started);
        return bootMs > 0 && end !== null && end.getTime() > bootMs;
    }).reduce((all, t) => all.concat(strings(t.reboot)), []);
    return names.filter((name, at) => names.indexOf(name) === at);
}

// The order that takes back what the last transaction changed in /; "" without
// the snapshot snap-pac takes. Only the last one: undoing an older one alone
// would mix its files with those of the later ones, pacman's database included.
// 0 is, for snapper, the system as it is now.
function undoCommand(transactions) {
    const last = (transactions ?? [])[0];
    const before = Number(last?.before) || 0, after = Number(last?.after) || 0;
    return before > 0 && last.result !== "open" ? `sudo snapper -c root undochange ${before}..${after}` : "";
}

// The orders Ajustes offers to copy, and never runs: this one compares each
// .pacnew with the file in use.
const MERGE_COMMAND = "sudo pacdiff";

function resultLabel(result) {
    return ({ completed: "Completada", failed: "Falló", interrupted: "Interrumpida", open: "Sin terminar" })[result] ?? "";
}

// The types the Arch Security Tracker uses; one it adds later is shown as it comes.
const advisoryTypes = {
    "arbitrary code execution": "ejecución de código",
    "arbitrary command execution": "ejecución de órdenes",
    "arbitrary file overwrite": "sobrescritura de archivos",
    "arbitrary filesystem access": "acceso al sistema de archivos",
    "access restriction bypass": "evasión de restricciones",
    "authentication bypass": "evasión de la autenticación",
    "certificate verification bypass": "certificados sin comprobar",
    "content spoofing": "contenido falsificado",
    "cross-site request forgery": "petición falsificada entre sitios",
    "cross-site scripting": "scripts entre sitios",
    "denial of service": "denegación de servicio",
    "directory traversal": "acceso a carpetas ajenas",
    "incorrect calculation": "cálculo incorrecto",
    "information disclosure": "fuga de información",
    "insufficient validation": "validación insuficiente",
    "man-in-the-middle": "interceptación de la conexión",
    "multiple issues": "varios problemas",
    "open redirect": "redirección abierta",
    "private key recovery": "recuperación de la clave privada",
    "privilege escalation": "escalada de privilegios",
    "same-origin policy bypass": "evasión del mismo origen",
    "sandbox escape": "salida del aislamiento",
    "session hijacking": "robo de sesión",
    "signature forgery": "firma falsificada",
    "silent downgrade": "degradación silenciosa",
    "time alteration": "alteración de la hora",
    "url request injection": "inyección en la URL",
    "xml external entity injection": "inyección de entidades XML",
    "unknown": "sin precisar"
};
function advisoryType(type) {
    return advisoryTypes[String(type ?? "").toLowerCase()] ?? String(type ?? "");
}

function severityLabel(severity) {
    return ({ Critical: "Crítica", High: "Alta", Medium: "Media", Low: "Baja" })[severity] ?? "Sin clasificar";
}
