.pragma library
// The words two domains share to say what they know and what became of a
// request (docs/architecture/adr-012-reading-contract.md). Pure: each service
// keeps its own transport, and nothing here asks, retries or writes.

// What a reading is worth, apart from whether its value is the wanted one.
var QUALITIES = ["unknown", "loading", "live", "stale", "unavailable", "denied", "error"];
// What became of a request. The last four end it.
var OPEN = ["sent", "accepted"];
var TERMINAL = ["applied", "divergent", "partial", "failed", "cancelled"];

function reading(source, instance, revision, target, at, quality, value, reason) {
    return {
        source: source, instance: String(instance), revision: revision, target: target,
        observedMonotonicMs: at, quality: QUALITIES.includes(quality) ? quality : "unknown",
        value: value === undefined ? null : value, reason: reason || ""
    };
}

// The reading to keep. One from an instance that is not the current one is
// dropped whatever its revision says: revisions only compare within a life of
// the provider. Within it, an older revision never replaces a newer one.
function accept(current, next, instance) {
    if (!next || next.instance !== String(instance))
        return current;
    if (current && current.instance === next.instance && next.revision < current.revision)
        return current;
    return next;
}

// The provider restarted or went away: the value stays, marked as old.
function expire(current, reason) {
    return current ? Object.assign({}, current, { quality: current.value === null ? "unavailable" : "stale", reason: reason || "" }) : current;
}

function begin(id, target, wanted) {
    return { id: id, target: target, wanted: wanted, state: "sent", reason: "" };
}

function ended(operation) {
    return !operation || TERMINAL.includes(operation.state);
}

// One event about operation `id`. The same object comes back when the event
// changes nothing: it is about another operation, it repeats the acceptance,
// or it arrives after the end. So a result is announced once at most, by
// whoever sees the object change into a terminal state.
function step(operation, id, event, reason) {
    if (!operation || operation.id !== id || ended(operation))
        return operation;
    if (!OPEN.concat(TERMINAL).includes(event) || event === operation.state || event === "sent")
        return operation;
    return Object.assign({}, operation, { state: event, reason: reason || "" });
}

function label(state) {
    return ({ sent: "Enviado", accepted: "Aceptado", applied: "Aplicado", divergent: "Aplicado, con cambios de fuera",
        partial: "Aplicado en parte", failed: "Falló", cancelled: "Cancelado" })[state] || "";
}

function qualityLabel(quality) {
    return ({ unknown: "Sin lectura", loading: "Leyendo…", live: "", stale: "Última lectura conocida",
        unavailable: "No disponible", denied: "Sin permiso", error: "No se pudo comprobar" })[quality] || "";
}
