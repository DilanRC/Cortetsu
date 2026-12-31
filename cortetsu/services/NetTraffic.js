.pragma library
// Traffic from /proc/net/dev, one baseline per interface. Pure: the reading,
// the monotonic time and the interface kinds come from NetworkUsage.qml, and
// cortetsu/tests/test-net-traffic.node.js replays traces against it.

// Two readings further apart than this say nothing about "now".
var MAX_GAP_MS = 10000;
// Kinds whose bytes also cross a physical interface, or never leave the
// computer: adding them would count the same traffic twice.
var LOGICAL = ["bridge", "tunnel", "veth", "linked", "vlan", "bond", "team", "wireguard", "macvlan", "macvtap", "ipvlan", "vxlan", "geneve", "dummy", "type65534"];
// The last minute, one point per reading.
var HISTORY = 30;

// download, upload and the two rates add the physical interfaces up. null: it
// cannot be said, which is not zero. `attribution` is "none" with nothing read,
// "complete", or "incomplete" while an interface has no known kind: then there
// is no total, because it could count the same bytes twice.
function empty() {
    return { interfaces: {}, kinds: {}, epoch: 0, attribution: "none", download: null, upload: null, downloadRate: null, uploadRate: null,
        downloads: [], uploads: [] };
}

// null when the text is not a /proc/net/dev table: the caller keeps what it had.
function parse(raw) {
    const rows = String(raw || "").split("\n").slice(2).filter(line => line.trim());
    const found = {};
    for (const line of rows) {
        const cut = line.lastIndexOf(":");
        const name = line.slice(0, cut).trim();
        const fields = line.slice(cut + 1).trim().split(/\s+/);
        // Eight receive columns, then the transmit ones: the bytes sent are
        // the ninth, so a shorter row is not a reading.
        if (cut < 1 || fields.length < 9 || !/^\d+$/.test(fields[0]) || !/^\d+$/.test(fields[8]))
            continue;
        found[name] = { rx: Number(fields[0]), tx: Number(fields[8]) };
    }
    return Object.keys(found).length ? found : null;
}

// "physical" is added up, "logical" is listed apart, "pending" is neither.
function role(kind) {
    return kind === "physical" ? "physical" : LOGICAL.indexOf(kind || "") >= 0 ? "logical" : "pending";
}

function names(state, wanted) {
    return Object.keys(state.interfaces).filter(name => role(state.kinds[name]) === wanted).sort();
}

function total(state) {
    const sum = { attribution: "none", download: null, upload: null, downloadRate: null, uploadRate: null };
    const all = Object.keys(state.interfaces);
    if (all.length > 0)
        sum.attribution = names(state, "pending").length > 0 ? "incomplete" : "complete";
    if (sum.attribution === "complete") {
        sum.download = sum.upload = 0;
        for (const name of names(state, "physical")) {
            const item = state.interfaces[name];
            sum.download += item.rx;
            sum.upload += item.tx;
            // One that has just appeared has no rate yet; the others do.
            if (item.rxRate !== null) {
                sum.downloadRate = (sum.downloadRate || 0) + item.rxRate;
                sum.uploadRate = (sum.uploadRate || 0) + item.txRate;
            }
        }
    }
    return Object.assign({}, state, sum);
}

// { name: index } from /proc/net/igmp, which lists every interface that is up:
// the same name with another index is another interface.
function indices(raw) {
    const out = {};
    for (const line of String(raw || "").split("\n")) {
        const found = /^(\d+)\s+(.+?)\s*:\s/.exec(line);
        if (found)
            out[found[2]] = Number(found[1]);
    }
    return out;
}

// One reading at `at` (monotonic ms). Interfaces that went away are dropped,
// and one that comes back starts from a new baseline. A counter that went down
// was reset: new epoch, no rate until the next reading. `ids` is what
// indices() says; without it an interface is known by its name alone.
function sample(state, raw, at, ids) {
    const read = parse(raw);
    if (!read)
        return null;
    const interfaces = {}, kinds = Object.assign({}, state.kinds);
    for (const name of Object.keys(state.interfaces)) {
        if (!read[name])
            delete kinds[name];
    }
    let epoch = state.epoch;
    for (const name of Object.keys(read)) {
        if (name === "lo")
            continue;
        const now = read[name];
        const old = state.interfaces[name];
        const index = ids && ids[name] !== undefined ? ids[name] : old ? old.index : 0;
        const same = !!old && (!old.index || !index || old.index === index);
        const gap = same ? at - old.at : 0;
        const follows = same && gap > 0 && gap <= MAX_GAP_MS && now.rx >= old.rx && now.tx >= old.tx;
        // What was known about the one that had this name is not about this one.
        if (old && !same)
            delete kinds[name];
        interfaces[name] = {
            rx: now.rx, tx: now.tx, at: at, index: index,
            epoch: follows ? old.epoch : ++epoch,
            rxRate: follows ? (now.rx - old.rx) * 1000 / gap : null,
            txRate: follows ? (now.tx - old.tx) * 1000 / gap : null
        };
    }
    const next = total(Object.assign({}, state, { interfaces: interfaces, kinds: kinds, epoch: epoch }));
    next.downloads = state.downloads.concat([next.downloadRate]).slice(-HISTORY);
    next.uploads = state.uploads.concat([next.uploadRate]).slice(-HISTORY);
    return next;
}

// What a classification is about. An answer about another set is of no use.
function topology(state) {
    return Object.keys(state.interfaces).sort().map(name => name + "#" + state.interfaces[name].index).join(" ");
}

// The kinds the probe answered for the interfaces of `asked` (topology()), or
// null when the answer is not one or came late. The last reading is worked out
// again with them, its point in the series too: it is the same instant. The
// points before it stay empty.
function classify(state, text, asked) {
    if (asked !== undefined && asked !== topology(state))
        return null;
    let kinds;
    try {
        kinds = JSON.parse(text);
    } catch (error) {
        return null;
    }
    if (!kinds || typeof kinds !== "object" || Array.isArray(kinds))
        return null;
    const next = total(Object.assign({}, state, { kinds: kinds }));
    if (state.downloads.length > 0) {
        next.downloads = state.downloads.slice(0, -1).concat([next.downloadRate]);
        next.uploads = state.uploads.slice(0, -1).concat([next.uploadRate]);
    }
    return next;
}

// The stretches of a series with data, as [{ at, value }]: a line is not drawn
// across what nobody measured.
function stretches(series) {
    const out = [];
    let open = null;
    series.forEach((value, at) => {
        if (value === null)
            open = null;
        else if (open)
            open.push({ at: at, value: value });
        else
            out.push(open = [{ at: at, value: value }]);
    });
    return out;
}
