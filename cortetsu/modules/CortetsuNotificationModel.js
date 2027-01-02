.pragma library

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

// The ids of `previousIds` that an edit of the file by another writer removed,
// and every id the file holds now.
function externalEdit(previousIds, entries) {
    // [] alone is not a clear event. It can be our own previous save, read
    // again after a newer notification has arrived. Explicit clear commands
    // have a separate owner revision; ordinary file edits remove saved IDs.
    const next = normaliseEntries(entries);
    if (next === null)
        return null;
    const savedIds = next.map(item => item.id);
    const kept = new Set(savedIds);
    return {removed: Array.from(previousIds).filter(id => !kept.has(id)), savedIds};
}

// Half of the 1 MiB frame the owner accepts, so the rest of the request fits.
const patchLimit = 512 * 1024;

// The owner counts UTF-8 bytes; a CJK character is one unit here and three there.
function utf8Length(text) {
    let bytes = text.length;
    for (let i = 0; i < text.length; ++i) {
        const code = text.charCodeAt(i);
        // Each half of a surrogate pair is two of its four bytes.
        if (code >= 0x80)
            bytes += code < 0x800 || (code >= 0xd800 && code <= 0xdfff) ? 1 : 2;
    }
    return bytes;
}

// The next save: only the entries that changed since the last one (newest
// first) and the ids that left. `sent` is how many entries it covers, counted
// from the oldest: a burst that does not fit in one frame leaves the newest for
// the following save, because the owner puts every arrival before the saved
// ones. An entry too big for any frame is covered without being sent.
function patchRequest(entries, removed, savedIds, clearRevision, limits) {
    if (!exactRevision(clearRevision))
        return null;
    const request = {added: [], changed: [], removed: Array.from(removed).slice(0, 2048),
        clear_revision: clearRevision, limit: limits?.total ?? 0, app_limit: limits?.app ?? 0};
    let size = 0;
    let sent = 0;
    for (const entry of Array.from(entries).reverse()) {
        const length = utf8Length(JSON.stringify(entry));
        if (length <= patchLimit) {
            if (sent >= 2048 || size + length > patchLimit)
                break;
            size += length;
            (savedIds.has(entry.id) ? request.changed : request.added).push(entry);
        }
        sent += 1;
    }
    request.added.reverse();
    request.changed.reverse();
    return {request, sent};
}

// The owner names the file before and after the save by its MD5 (Qt.md5) and
// the ids that did not stay: dismissed by another writer, or past a limit.
function parsePatch(text) {
    try {
        const answer = JSON.parse(text);
        const hash = value => typeof value === "string" && /^[0-9a-f]{32}$/.test(value);
        if (!hash(answer.digest) || !(answer.base === "" || hash(answer.base)) || !exactRevision(answer.count)
            || !Array.isArray(answer.removed) || answer.removed.some(id => typeof id !== "string"))
            return null;
        return answer;
    } catch (_) { return null; }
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
    // moved: what was read from the history before this marker may be older than the clear.
    return {clear: previous !== null && next.revision > previous.revision,
        moved: previous !== null && (next.revision !== previous.revision || (next.pending === true) !== previous.pending),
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

// Both deadlines of a popup: `expire` for every screen, and `fullscreen` for
// one with a fullscreen window when that is sooner (0 when it is not). With
// every screen fullscreen the sooner one is the popup's own.
function popupTimeouts(requested, defaultMs, expire, fullscreenMs, everywhere) {
    const normal = popupTimeout(requested, defaultMs, expire);
    const sooner = popupTimeout(requested, defaultMs, expire, fullscreenMs);
    if (everywhere)
        return {expire: sooner, fullscreen: 0};
    return {expire: normal, fullscreen: sooner > 0 && (normal === 0 || sooner < normal) ? sooner : 0};
}

// The popups one screen draws.
function popupsOn(items, fullscreen, suppressed) {
    if (!fullscreen)
        return items;
    return suppressed ? [] : items.filter(item => !item.fullscreenDone);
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
