.pragma library

// Recent lyrics per track. A failed lookup (helper error, network down) is
// remembered only for RETRY_MS: it is not "this song has no lyrics", so the
// song is looked up again once it plays after that, and a real answer
// replaces it. An empty answer that did succeed is kept like any other.
const LIMIT = 12;
const RETRY_MS = 5 * 60 * 1000;

function store(cache, order, key, value) {
    const next = Object.assign({}, cache);
    next[key] = value;
    const nextOrder = order.filter(k => k !== key).concat([key]);
    while (nextOrder.length > LIMIT)
        delete next[nextOrder.shift()];
    return { cache: next, order: nextOrder };
}

function failure(now) {
    return { source: "", synced: false, lines: [], failed: true, at: now };
}

// Whether an answer may overwrite what the cache holds for a track.
function replaceable(entry) {
    return !entry || entry.failed === true;
}

// Whether a helper that exited with `code` records a failure over `entry`:
// a new failure also replaces an old one, so its retry time starts again.
function failsOnExit(entry, code) {
    return code !== 0 && replaceable(entry);
}

// Whether the track has to be looked up (again).
function needsLookup(entry, now) {
    return !entry || (entry.failed === true && !(now - entry.at < RETRY_MS));
}
