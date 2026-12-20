.pragma library

// What the world clock card shows for a report of `cortetsu-worldclock`, and
// the arguments the card sends back. The helper owns the tz database (every
// offset, DST rule and zone name); this file only does arithmetic on the
// offsets it returned and formats Spanish text. A report stays valid until
// its earliest `nextChange`, so the card never asks again by the minute.

const MAX_ZONES = 12;
const ZONE = /^[A-Za-z0-9_+-]+(\/[A-Za-z0-9_+-]+)*$/;
const MINUS = "−";

function validZone(name) {
    return typeof name === "string" && name.length > 0 && name.length <= 64
        && ZONE.test(name) && !name.split("/").some(part => part === "." || part === "..");
}

// The saved preference, whatever it holds: valid, unique, at most MAX_ZONES.
function sanitise(list) {
    const out = [];
    for (const name of Array.from(list ?? [])) {
        if (validZone(name) && !out.includes(name) && out.length < MAX_ZONES)
            out.push(name);
    }
    return out;
}

function add(list, zone) {
    const current = sanitise(list);
    if (!validZone(zone) || current.includes(zone) || current.length >= MAX_ZONES)
        return current;
    return current.concat([zone]);
}

// What add() would do: "added", "duplicate", "full" or "invalid".
function addOutcome(list, zone) {
    const current = sanitise(list);
    if (!validZone(zone))
        return "invalid";
    if (current.includes(zone))
        return "duplicate";
    return current.length >= MAX_ZONES ? "full" : "added";
}

// The local calendar day of an instant, to notice midnight.
function dayKey(ms) {
    const date = new Date(ms);
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()}`;
}

function remove(list, zone) {
    return sanitise(list).filter(name => name !== zone);
}

function isFull(list) {
    return sanitise(list).length >= MAX_ZONES;
}

function pad(n) {
    return n < 10 ? `0${n}` : String(n);
}

// "14:05", or "2:05 p. m." with the 12 hour preference.
function clockText(hour, minute, twelve) {
    if (!twelve)
        return `${pad(hour)}:${pad(minute)}`;
    return `${hour % 12 === 0 ? 12 : hour % 12}:${pad(minute)} ${hour < 12 ? "a. m." : "p. m."}`;
}

// "+5 h", "−1 h 30", "+12 h 45", "+30 min"; "Misma hora" for none.
function offsetLabel(diffMinutes) {
    const diff = Math.round(Number(diffMinutes) || 0);
    if (diff === 0)
        return "Misma hora";
    const sign = diff < 0 ? MINUS : "+";
    const total = Math.abs(diff);
    const hours = Math.floor(total / 60);
    const minutes = total % 60;
    if (hours === 0)
        return `${sign}${minutes} min`;
    return minutes === 0 ? `${sign}${hours} h` : `${sign}${hours} h ${minutes}`;
}

function dayLabel(delta) {
    switch (delta) {
    case -2: return "anteayer";
    case -1: return "ayer";
    case 0: return "hoy";
    case 1: return "mañana";
    case 2: return "pasado mañana";
    default: return delta < 0 ? `hace ${-delta} días` : `en ${delta} días`;
    }
}

function capital(text) {
    return text.length > 0 ? text[0].toUpperCase() + text.slice(1) : text;
}

// The UTC fields of an instant moved by an offset: wall time of that zone.
function wall(epoch, offset) {
    const date = new Date((epoch + offset) * 1000);
    return { hour: date.getUTCHours(), minute: date.getUTCMinutes(), day: Math.floor((epoch + offset) / 86400) };
}

// The earliest instant at which any offset in the report changes, or Infinity.
function validUntil(report) {
    let first = Infinity;
    const entries = [report?.local].concat(Array.isArray(report?.zones) ? report.zones : []);
    for (const entry of entries) {
        const change = entry?.nextChange;
        if (typeof change === "number" && change < first)
            first = change;
    }
    return first;
}

function isStale(report, nowEpoch) {
    return !report || nowEpoch >= validUntil(report);
}

// One entry of a report at `nowEpoch`, as the card draws it.
function row(entry, local, nowEpoch, twelve) {
    if (!entry || entry.error)
        return { zone: String(entry?.zone ?? ""), city: String(entry?.zone ?? ""), error: String(entry?.error ?? "zona desconocida"), time: "", relative: "", detail: "" };
    const here = wall(nowEpoch, Number(local?.offset) || 0);
    const there = wall(nowEpoch, Number(entry.offset) || 0);
    const delta = there.day - here.day;
    const diff = Math.round(((Number(entry.offset) || 0) - (Number(local?.offset) || 0)) / 60);
    const time = clockText(there.hour, there.minute, twelve);
    const relative = dayLabel(delta);
    const difference = offsetLabel(diff);
    return {
        zone: entry.zone, city: entry.city ?? entry.zone, error: "", time, dayDelta: delta, diffMinutes: diff,
        relative: capital(relative), difference, abbr: String(entry.abbr ?? ""),
        detail: `${capital(relative)} · ${difference}`,
        spoken: `${entry.city ?? entry.zone}, ${time}, ${relative}, ${diff === 0 ? "misma hora que aquí" : `${offsetLabel(diff)} respecto a aquí`}`
    };
}

function rows(report, nowEpoch, twelve) {
    if (!report || !Array.isArray(report.zones))
        return [];
    return report.zones.map(entry => row(entry, report.local, nowEpoch, twelve));
}

// The local zone, first line of the card.
function localRow(report, nowEpoch, twelve) {
    if (!report?.local || typeof report.local.offset !== "number")
        return null;
    const there = wall(nowEpoch, report.local.offset);
    const name = typeof report.local.zone === "string" ? report.local.zone.split("/").pop().replace(/_/g, " ") : "";
    return { city: "Aquí", detail: name.length > 0 ? name : String(report.local.abbr ?? ""), time: clockText(there.hour, there.minute, twelve) };
}

// Milliseconds to the next minute change, so the clocks tick together.
function msToNextMinute(nowMs) {
    return 60000 - (nowMs % 60000) + 20;
}

// "7:05" or "07:05" only; the helper checks again.
function validClock(text) {
    return /^([01]?\d|2[0-3]):[0-5]\d$/.test(String(text ?? "").trim());
}

function searchArguments(query) {
    const text = String(query ?? "").trim();
    return text.length === 0 ? [] : ["search", text];
}

function convertArguments(time, zones, date) {
    const clock = String(time ?? "").trim();
    const list = sanitise(zones);
    if (!validClock(clock))
        return [];
    return ["convert"].concat(date ? ["--date", date] : [], [clock], list);
}

function nowArguments(zones) {
    return ["now"].concat(sanitise(zones));
}

function parseReport(text) {
    try {
        const value = JSON.parse(text);
        return value && typeof value === "object" && !Array.isArray(value) ? value : null;
    } catch (_) {
        return null;
    }
}

function parseResults(text) {
    const value = parseReport(text);
    return Array.isArray(value?.results) ? value.results.filter(r => validZone(r?.zone)) : [];
}

// The query a search answer belongs to ("" when it does not say).
function parseQuery(text) {
    const value = parseReport(text);
    return typeof value?.query === "string" ? value.query.trim() : "";
}

// Second line of a search result: "Spain · Europe".
function resultDetail(result) {
    const parts = [result?.country, result?.detail, result?.region].filter(part => typeof part === "string" && part.length > 0);
    return parts.slice(0, 2).join(" · ");
}
