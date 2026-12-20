.pragma library

// What the Alarm card shows for a state written by cortetsu-alarm, and the
// arguments a form sends back. The helper owns every rule (the clock, the
// days, validation); this file only formats and builds argument lists.

const SHORT_DAYS = ["Lu", "Ma", "Mi", "Ju", "Vi", "Sá", "Do"];
const SPOKEN_DAYS = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"];

function alarms(state) {
    return Array.isArray(state?.alarms) ? state.alarms : [];
}

function ringing(state) {
    return Array.isArray(state?.ringing) ? state.ringing : [];
}

function missed(state) {
    return Array.isArray(state?.missed) ? state.missed : [];
}

// An alarm that will ring: on, or a one-time alarm that is only snoozed.
function isWaiting(alarm) {
    return (Number(alarm?.nextFire) || 0) > 0;
}

// The alarm that rings first, or null.
function nextAlarm(state) {
    let best = null;
    for (const alarm of alarms(state)) {
        if (isWaiting(alarm) && (best === null || alarm.nextFire < best.nextFire))
            best = alarm;
    }
    return best;
}

function daysLabel(days) {
    // A ListView hands its rows over as variants, where `days` is a list
    // wrapper that Array.isArray rejects; Array.from reads both.
    const list = days ? Array.from(days).map(Number) : [];
    if (list.length === 0)
        return "Una vez";
    const key = list.join("");
    if (key === "1234567")
        return "Todos los días";
    if (key === "12345")
        return "Laborables";
    if (key === "67")
        return "Fin de semana";
    return list.map(day => SHORT_DAYS[day - 1] ?? "").filter(Boolean).join(" ");
}

function startOfDay(ms) {
    const date = new Date(ms);
    return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
}

// "hoy", "mañana", or the weekday ("el jueves") of the next ring.
function whenLabel(alarm, nowMs) {
    if (!isWaiting(alarm))
        return "Desactivada";
    const at = alarm.nextFire * 1000;
    const days = Math.round((startOfDay(at) - startOfDay(nowMs)) / 86400000);
    if (days <= 0)
        return "Hoy";
    if (days === 1)
        return "Mañana";
    return `El ${SPOKEN_DAYS[new Date(at).getDay()]}`;
}

// One line under the time: "Laborables · Despertar".
function detail(alarm) {
    if (alarm?.damaged === true)
        return "Días dañados: elimínala y créala de nuevo";
    const label = String(alarm?.label ?? "").trim();
    return label.length > 0 ? `${daysLabel(alarm?.days)} · ${label}` : daysLabel(alarm?.days);
}

// Small indicator for the card's tab: the time of the next alarm, or "".
function indicator(state) {
    const alarm = nextAlarm(state);
    return alarm ? String(alarm.time) : "";
}

function ringingTitle(entry) {
    const label = String(entry?.label ?? "").trim();
    return label.length > 0 ? `${entry.time} · ${label}` : String(entry?.time ?? "");
}

// Arguments of `cortetsu-alarm add` from the three fields. Days: empty is
// every day, "una vez" a single time, anything else goes to the helper's
// parser unchanged (it explains what is wrong).
function addArguments(time, days, label) {
    const args = ["add", String(time ?? "").trim()];
    const spoken = String(days ?? "").trim().toLowerCase();
    if (spoken === "una vez" || spoken === "una" || spoken === "once")
        args.push("--once");
    else if (spoken.length > 0)
        args.push("--days", spoken);
    const text = String(label ?? "").trim();
    if (text.length > 0)
        args.push("--label", text);
    return args;
}
