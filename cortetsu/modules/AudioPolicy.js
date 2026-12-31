.pragma library

function request(current, requested, maximum, protectedIncrease, maxIncrease) {
    if (!Number.isFinite(requested))
        return current;
    const bounded = Math.max(0, Math.min(maximum, requested));
    return protectedIncrease && bounded > current
        ? Math.min(bounded, current + maxIncrease) : bounded;
}

// MIC-03: a device switch is confirmed only when PipeWire reports the
// requested node as the default; the request alone proves nothing.
function switchConfirmed(wantedId, current) {
    return wantedId !== null && wantedId !== undefined && !!current && nodeKey(current) === wantedId;
}

// PipeWire gives the number of a node that left to the next one. The serial is
// never used again, and the name says which device it is.
function nodeKey(node) {
    return node ? `${node.id}:${node.properties?.["object.serial"] ?? ""}:${node.name ?? ""}` : "";
}
