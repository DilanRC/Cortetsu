.pragma library

// Where the Integrations Center can be and how it got there. Pure: no QML, no
// state of its own (docs/INTEGRATIONS_CENTER.md).
//
// A place is a `ref`: { section, view?, ...keys }. A section draws whatever its
// ref says, so a link from another section, a search result, the launcher and
// the CLI all lead to the same place the same way.

// id: also the section of `cortetsu-center`. ids: the INT-* it needs, the
// first one is its switch and the rest are extras inside it. letter: G + letter.
// file: loaded by URL, only while the section is on screen.
const sections = Object.freeze([
    { id: "home", group: "", title: "Inicio", icon: "home", letter: "I", ids: [], file: "HomeSection", keywords: "atención hoy pendiente resumen" },
    { id: "github", group: "Trabajo", title: "GitHub", icon: "code", letter: "H", ids: ["INT-DEV-01"], file: "GitHubSection", keywords: "repositorio pull request pr issue actions ci ejecución rama" },
    { id: "vercel", group: "Trabajo", title: "Vercel", icon: "rocket_launch", letter: "V", ids: ["INT-DEV-02"], file: "VercelSection", keywords: "despliegue deploy proyecto vista previa producción" },
    { id: "calendar", group: "Agenda", title: "Calendario", icon: "calendar_month", letter: "C", ids: ["INT-PROD-01"], file: "CalendarSection", keywords: "google evento semana agenda entrega" },
    { id: "tasks", group: "Agenda", title: "Tareas", icon: "task_alt", letter: "T", ids: ["INT-PROD-02"], file: "TasksSection", keywords: "google tasks pendiente lista entrega" },
    { id: "aur", group: "Sistema", title: "AUR", icon: "package_2", letter: "A", ids: ["INT-DEV-05"], file: "AurSection", keywords: "paquetes arch repositorio usuarios actualizaciones" },
    { id: "security", group: "Sistema", title: "Seguridad", icon: "shield", letter: "S", ids: ["INT-DEV-07", "INT-DEV-06"], file: "SecuritySection", keywords: "arch security osv cve vulnerabilidad aviso" },
    { id: "news", group: "Sistema", title: "Noticias de Arch", icon: "newspaper", letter: "N", ids: ["INT-DEV-04"], file: "NewsSection", keywords: "noticia intervención manual" },
    { id: "sync", group: "Sistema", title: "Sincronización", icon: "sync_alt", letter: "Y", ids: ["INT-PERS-04"], file: "SyncSection", keywords: "exportar importar copia diferencias configuración" },
    { id: "tailscale", group: "Red", title: "Tailscale", icon: "lan", letter: "L", ids: ["INT-DISP-05"], file: "TailscaleSection", keywords: "vpn máquinas ip red privada" },
    { id: "warp", group: "Red", title: "WARP", icon: "vpn_lock", letter: "W", ids: ["INT-DEV-03"], file: "WarpSection", keywords: "cloudflare vpn dns" },
    { id: "weather", group: "Ambiente", title: "Tiempo y mapa", icon: "partly_cloudy_day", letter: "E", ids: ["INT-INFO-01", "INT-INFO-02"], file: "WeatherSection", keywords: "pronóstico clima open-meteo openstreetmap lugar lluvia" },
    { id: "climate", group: "Ambiente", title: "Fondos por clima", icon: "wallpaper", letter: "F", ids: ["INT-PERS-03"], file: "ClimateSection", keywords: "fondo según el clima cielo" },
    { id: "workshop", group: "Ambiente", title: "Steam Workshop", icon: "storefront", letter: "K", ids: ["INT-PERS-02"], file: "WorkshopSection", keywords: "wallpaper engine suscripción fondo animado" }
].map(entry => Object.freeze(entry)));

function all() { return sections; }
function find(id) { return sections.find(entry => entry.id === id) ?? null; }
function isSection(id) { return find(id) !== null; }

// The menu: groups in order, each with its sections.
function groups() {
    const out = [];
    for (const entry of sections) {
        let group = out.find(one => one.title === entry.group);
        if (!group) out.push(group = { title: entry.group, sections: [] });
        group.sections.push(entry);
    }
    return out;
}

// Where a key after G leads, a section or a ref. Unknown letters go nowhere.
function sectionForLetter(text) {
    const letter = String(text ?? "").toUpperCase();
    if (letter === "U") return { section: "aur", tab: "updates" };
    return sections.find(entry => entry.letter === letter)?.id ?? "";
}

function neighbour(id, delta) {
    const index = sections.findIndex(entry => entry.id === id);
    return sections[Math.max(0, Math.min(sections.length - 1, index + delta))].id;
}

function plain(text) {
    return String(text ?? "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

// Sections that match every word, for the search field and the launcher.
function matching(query) {
    const words = plain(query).split(/\s+/).filter(word => word);
    if (words.length === 0) return [];
    return sections.filter(entry => {
        const text = plain(`${entry.title} ${entry.keywords}`);
        return words.every(word => text.includes(word));
    });
}

// A ref from outside (IPC, launcher, another section): only plain values, and
// only a known section. Anything else is Inicio.
function cleanRef(raw) {
    if (typeof raw === "string") raw = { section: raw };
    if (!raw || typeof raw !== "object" || !isSection(raw.section)) return { section: "home" };
    const ref = {};
    for (const key of Object.keys(raw).slice(0, 16)) {
        const value = raw[key];
        if (["string", "number", "boolean"].includes(typeof value))
            ref[key] = typeof value === "string" ? value.slice(0, 4096) : value;
    }
    return ref;
}

function key(ref) {
    return JSON.stringify(Object.keys(ref).sort().map(name => [name, ref[name]]));
}
function same(a, b) { return key(a) === key(b); }

// ---- The way back ----------------------------------------------------------
//
// { entries: [{ ref, state }], index }. `state` is whatever the section gave
// when it was left (filters, chosen row, scroll) and gets back on return.
// Every function returns a new history.
const LIMIT = 50;

function start(ref) { return { entries: [{ ref: cleanRef(ref), state: null }], index: 0 }; }
function current(history) { return history.entries[history.index]; }
function canBack(history) { return history.index > 0; }
function canForward(history) { return history.index < history.entries.length - 1; }

function remember(history, state) {
    const entries = history.entries.slice();
    entries[history.index] = { ref: entries[history.index].ref, state: state ?? null };
    return { entries, index: history.index };
}

// Going somewhere drops what was ahead, as in a browser. Going where one
// already is does nothing.
function visit(history, ref) {
    const next = cleanRef(ref);
    if (same(current(history).ref, next)) return history;
    const entries = history.entries.slice(0, history.index + 1).concat([{ ref: next, state: null }]).slice(-LIMIT);
    return { entries, index: entries.length - 1 };
}

// The same visit seen elsewhere (another week): it does not add to the way back.
function replace(history, ref) {
    const entries = history.entries.slice();
    entries[history.index] = { ref: cleanRef(ref), state: null };
    return { entries, index: history.index };
}

function step(history, delta) {
    const index = Math.max(0, Math.min(history.entries.length - 1, history.index + delta));
    return { entries: history.entries, index };
}

// Escape goes up, not back: from a run to its repository's list, from there to
// the section, and from the section nowhere (the window closes).
function parent(ref) {
    if (!ref.view) return null;
    return { section: ref.section };
}

// The last place, kept while the window is closed: without what it had read.
function resume(history) {
    return history && Array.isArray(history.entries) && history.entries.length > 0 ? history : start("home");
}

// ---- What has been seen working ----------------------------------------------
//
// From integraciones-registro.csv: a row there that says «simulado» is
// `simulated` here (test-center-proof.py). `read`: its data was read with the
// real account or service. Without a row, nothing is claimed.
const proofs = Object.freeze({
    github: { read: true, simulated: true },
    vercel: { read: true, simulated: true },
    calendar: { read: true, simulated: true },
    tasks: { read: true, simulated: true },
    news: { read: true, simulated: false },
    sync: { read: false, simulated: true },
    tailscale: { read: true, simulated: true },
    warp: { read: true, simulated: true },
    climate: { read: true, simulated: true }
});
function simulated(id) { return proofs[id]?.simulated === true; }
function proof(id) {
    const known = proofs[id];
    if (!known) return "";
    return [known.read ? "La lectura está comprobada con datos reales." : "", known.simulated ? "Las acciones solo se han probado en simulación." : ""]
        .filter(part => part).join(" ");
}

// ---- What the menu says of each section --------------------------------------

// `code` is a helper error code or "". A section is never told by colour only.
function status(enabled, code, count) {
    if (!enabled) return { icon: "", text: "Apagada", tone: "off" };
    if (code === "auth_required" || code === "scope_missing") return { icon: "key", text: "Falta iniciar sesión", tone: "warn" };
    if (code === "missing_tool") return { icon: "download", text: "Falta un programa", tone: "warn" };
    if (code === "offline" || code === "rate_limited") return { icon: "cloud_off", text: "Sin conexión", tone: "warn" };
    if (code) return { icon: "error", text: "Con error", tone: "bad" };
    if (count > 0) return { icon: "", text: count === 1 ? "1 aviso" : `${count} avisos`, tone: "count" };
    return { icon: "", text: "Activa", tone: "ok" };
}
