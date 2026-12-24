.pragma library

// Words the sections share: how long ago, how long, and what a state is called.

function plural(count, one, many) { return count === 1 ? `1 ${one}` : `${count} ${many}`; }

// "hace 5 min", "ayer", "en 3 días"… for anything near, the date for the rest.
function ago(iso, now) {
    const today = new Date(now ?? Date.now());
    // Only a date: it is counted in days of the calendar, not from midnight in UTC.
    const day = /^(\d{4})-(\d\d)-(\d\d)$/.exec(iso ?? "");
    const then = day ? new Date(+day[1], day[2] - 1, +day[3]).getTime() : Date.parse(iso ?? "");
    if (!Number.isFinite(then)) return "";
    const seconds = Math.round((today.getTime() - then) / 1000);
    const at = new Date(then);
    const ahead = Math.round((new Date(at.getFullYear(), at.getMonth(), at.getDate()) - new Date(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
    if (day && ahead === 0) return "hoy";
    if (day && ahead === -1) return "ayer";
    if (day && ahead < 0 && ahead > -30) return `hace ${-ahead} días`;
    if (seconds <= -60 && ahead < 30) {
        if (ahead > 1) return `en ${ahead} días`;
        if (ahead === 1) return "mañana";
        return seconds > -3600 ? `en ${Math.floor(-seconds / 60)} min` : `en ${Math.floor(-seconds / 3600)} h`;
    }
    if (Math.abs(seconds) < 60) return "ahora";
    if (seconds < 0) return `${at.getDate()}/${at.getMonth() + 1}/${at.getFullYear()}`;
    if (seconds < 3600) return `hace ${Math.floor(seconds / 60)} min`;
    if (seconds < 86400) return `hace ${Math.floor(seconds / 3600)} h`;
    const days = Math.floor(seconds / 86400);
    if (days === 1) return "ayer";
    if (days < 30) return `hace ${days} días`;
    return `${at.getDate()}/${at.getMonth() + 1}/${at.getFullYear()}`;
}

function duration(seconds) {
    if (!Number.isFinite(seconds)) return "";
    if (seconds < 60) return `${Math.round(seconds)} s`;
    if (seconds < 3600) return `${Math.floor(seconds / 60)} min ${Math.round(seconds % 60)} s`;
    return `${Math.floor(seconds / 3600)} h ${Math.floor(seconds % 3600 / 60)} min`;
}

// tone: ok, bad, busy, off. The view gives each its colour; the word and the
// icon carry the meaning.
const outcomes = {
    success: { text: "Correcta", icon: "check_circle", tone: "ok" },
    failure: { text: "Falló", icon: "cancel", tone: "bad" },
    timed_out: { text: "Sin tiempo", icon: "timer_off", tone: "bad" },
    startup_failure: { text: "No arrancó", icon: "cancel", tone: "bad" },
    action_required: { text: "Espera acción", icon: "front_hand", tone: "busy" },
    cancelled: { text: "Cancelada", icon: "block", tone: "off" },
    skipped: { text: "Omitida", icon: "skip_next", tone: "off" },
    neutral: { text: "Neutra", icon: "remove_circle", tone: "off" },
    stale: { text: "Caducada", icon: "history", tone: "off" }
};
// A run, a job, a step or a check of GitHub.
function outcome(item) {
    const done = outcomes[item?.conclusion ?? ""];
    if (done) return done;
    if (item?.status === "in_progress") return { text: "En curso", icon: "progress_activity", tone: "busy" };
    if (item?.status === "completed") return { text: "Terminada", icon: "check_circle", tone: "off" };
    return { text: "En cola", icon: "schedule", tone: "busy" };
}

const deployments = {
    READY: { text: "Listo", icon: "check_circle", tone: "ok" },
    ERROR: { text: "Falló", icon: "cancel", tone: "bad" },
    BLOCKED: { text: "Bloqueado", icon: "block", tone: "bad" },
    BUILDING: { text: "Construyendo", icon: "progress_activity", tone: "busy" },
    INITIALIZING: { text: "Empezando", icon: "progress_activity", tone: "busy" },
    QUEUED: { text: "En cola", icon: "schedule", tone: "busy" },
    CANCELED: { text: "Cancelado", icon: "block", tone: "off" }
};
function deployment(state) { return deployments[state] ?? { text: state || "Sin despliegue", icon: "help", tone: "off" }; }

function item(entry) {
    const pull = entry?.kind === "pr";
    if (entry?.state === "merged") return { text: "Fusionada", icon: "merge", tone: "ok" };
    if (entry?.state === "closed") return { text: "Cerrada", icon: pull ? "close" : "check_circle", tone: "off" };
    if (entry?.draft) return { text: "Borrador", icon: "edit_note", tone: "off" };
    return { text: "Abierta", icon: pull ? "call_merge" : "adjust", tone: "ok" };
}

// The sky of a WMO code (services/WeatherWallpaperRule.js names them) as an icon.
function skyIcon(sky, day) {
    return ({ despejado: day ? "sunny" : "clear_night", nublado: day ? "partly_cloudy_day" : "partly_cloudy_night", niebla: "foggy", lluvia: "rainy", nieve: "weather_snowy", tormenta: "thunderstorm" })[sky] ?? "cloud";
}

// Markdown that somebody else wrote, with nothing to fetch when it is drawn: a
// zero-width space keeps every "![" from being a picture and every "<" from
// being HTML, wherever it is. The usual tags of a template go first.
function markdown(body) {
    return body.replace(/<(https?:\/\/[^>\s]+)>/g, "$1")
        .replace(/<\/?(a|b|br|code|details|div|em|h[1-6]|hr|i|img|kbd|li|ol|p|picture|pre|source|span|strong|sub|summary|sup|table|tbody|td|th|thead|tr|ul)\b[^>]*>/gi, "")
        .replace(/</g, "<\u200b").replace(/!\[/g, "!\u200b[");
}
