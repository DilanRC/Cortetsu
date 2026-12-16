.pragma library

// The UI and its deterministic race tests use this same reducer. A merge
// response may acknowledge only the batch sent to the owner: it must never
// dismiss notifications that arrived while that request was in flight.
function exactRevision(value) {
    return typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
}

function normaliseEntries(value) {
    if (!Array.isArray(value) || value.length > 2048)
        return null;
    const seen = new Set();
    const result = [];
    for (const item of value) {
        if (!item || typeof item !== "object" || Array.isArray(item))
            return null;
        if (typeof item.id !== "string" && !(typeof item.id === "number" && Number.isSafeInteger(item.id)))
            return null;
        const id = String(item.id);
        if (!id || id.length > 512 || seen.has(id))
            return null;
        seen.add(id);
        result.push(Object.assign({}, item, {id}));
    }
    return result;
}

function parseHistory(text) {
    if (typeof text !== "string" || text.length > 1024 * 1024)
        return null;
    try { return normaliseEntries(JSON.parse(text)); }
    catch (_) { return null; }
}

function prepareBatch(baseIds, entries, clearRevision) {
    const next = normaliseEntries(entries);
    if (next === null || !Array.isArray(baseIds) || baseIds.length > 2048
        || baseIds.some(id => typeof id !== "string"))
        return null;
    const request = {base_ids: Array.from(new Set(baseIds)), entries: next};
    if (clearRevision !== undefined) {
        if (!exactRevision(clearRevision)) return null;
        request.clear_revision = clearRevision;
    }
    return request;
}

function reconcile(batch, verified) {
    const next = normaliseEntries(verified);
    if (next === null || !batch || !Array.isArray(batch.base_ids) || !Array.isArray(batch.entries))
        return null;
    const savedIds = next.map(item => item.id);
    const kept = new Set(savedIds);
    const submitted = new Set(batch.base_ids.concat(batch.entries.map(item => String(item.id))));
    return {removed: Array.from(submitted).filter(id => !kept.has(id)), savedIds};
}

function externalEdit(previousIds, entries) {
    // [] alone is not a clear event. It can be our own previous save, read
    // again after a newer notification has arrived. Explicit clear commands
    // have a separate owner revision; ordinary file edits remove saved IDs.
    return reconcile({base_ids: previousIds, entries: []}, entries);
}

function parseDnd(text) {
    try {
        const state = JSON.parse(text);
        if (!state || typeof state !== "object" || Array.isArray(state) || typeof state.dnd !== "boolean"
            || (state.revision !== undefined && !exactRevision(state.revision)))
            return null;
        return state;
    } catch (_) { return null; }
}

function observeClear(previous, next) {
    if (!next || typeof next !== "object" || Array.isArray(next) || !exactRevision(next.revision)
        || (next.pending !== undefined && typeof next.pending !== "boolean")
        || (previous !== null && next.revision < previous.revision))
        return null;
    return {clear: previous !== null && next.revision > previous.revision,
        state: {revision: next.revision, pending: next.pending === true}};
}

// Freedesktop expire_timeout: -1 asks the server for its default, 0 never
// expires, a positive value is milliseconds. With automatic expiry off, the
// server default is "never" (0); explicit client timeouts are still honoured.
// fullscreenMs, when given, is the server default while a window is fullscreen.
function popupTimeout(requested, defaultMs, expire, fullscreenMs) {
    if (typeof requested === "number" && requested >= 0)
        return requested;
    if (expire === false)
        return 0;
    if (Number.isInteger(fullscreenMs) && fullscreenMs >= 0)
        return fullscreenMs;
    return Number.isInteger(defaultMs) && defaultMs >= 0 ? defaultMs : 5000;
}

// Popups as the slots of the stack. `items` come newest first, as Notifs keeps
// them. The popups of one app share a slot, placed where its newest one is and
// ordered newest first. A critical notification never groups, nor does one
// that names no app: each is its own slot.
function popupSlots(items) {
    const slots = [];
    const apps = new Map();
    for (const item of items ?? []) {
        if (!item)
            continue;
        const app = item.appName ?? "";
        if (!app || item.urgency >= 2) {
            slots.push({key: `id:${item.key}`, items: [item]});
            continue;
        }
        let slot = apps.get(app);
        if (!slot) {
            slot = {key: `app:${app}`, items: []};
            apps.set(app, slot);
            slots.push(slot);
        }
        slot.items.push(item);
    }
    return slots;
}

// The local calendar day of a Date or of epoch milliseconds, "" without one.
function dayKey(time) {
    if (time === null || time === undefined || time === "")
        return "";
    const date = new Date(typeof time === "object" ? time.getTime() : Number(time));
    if (isNaN(date.getTime()))
        return "";
    const two = n => (n < 10 ? "0" : "") + n;
    return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;
}

// History order: newest day first (undated last), inside a day one app after
// another in order of first appearance, inside an app the incoming order.
function groupByDayApp(items) {
    const days = new Map();
    for (const item of items ?? []) {
        const day = dayKey(item?.time);
        const app = item?.appName ?? "";
        if (!days.has(day))
            days.set(day, new Map());
        const apps = days.get(day);
        if (!apps.has(app))
            apps.set(app, []);
        apps.get(app).push(item);
    }
    const result = [];
    for (const day of Array.from(days.keys()).sort().reverse())
        for (const group of days.get(day).values())
            result.push(...group);
    return result;
}

// "today", "yesterday" or "other", against the caller's clock.
function dayRelation(key, now) {
    if (key === dayKey(now))
        return "today";
    const before = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    return key === dayKey(before) ? "yesterday" : "other";
}
