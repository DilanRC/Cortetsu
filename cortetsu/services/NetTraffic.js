.pragma library
// Traffic from /proc/net/dev, one baseline per interface. Pure: the reading,
// the monotonic time and the interface kinds come from NetworkUsage.qml, and
// cortetsu/tests/test-net-traffic.node.js replays traces against it.

// Two readings further apart than this say nothing about "now".
var MAX_GAP_MS = 10000;
// Kinds whose bytes also cross a physical interface, or never leave the
// computer: adding them would count the same traffic twice.
var LOGICAL = ["bridge", "tunnel", "veth", "vlan", "bond", "wireguard", "macvlan", "ipvlan", "vxlan", "dummy", "type65534"];

function empty() {
    return { interfaces: {}, kinds: {}, epoch: 0, download: 0, upload: 0, downloadRate: 0, uploadRate: 0, complete: true };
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

// true: part of the total. An unknown kind is, so that no traffic is lost.
function counts(kind) {
    return !LOGICAL.includes(kind);
}

function total(state) {
    const sum = { download: 0, upload: 0, downloadRate: 0, uploadRate: 0, complete: true };
    for (const name of Object.keys(state.interfaces)) {
        const kind = state.kinds[name] || "";
        if (!counts(kind))
            continue;
        const item = state.interfaces[name];
        sum.download += item.rx;
        sum.upload += item.tx;
        sum.downloadRate += item.rxRate;
        sum.uploadRate += item.txRate;
        if (kind !== "physical")
            sum.complete = false;
    }
    return Object.assign({}, state, sum);
}

// One reading at `at` (monotonic ms). Interfaces that went away are dropped,
// and one that comes back starts from a new baseline. A counter that went down
// was reset: new epoch, no rate until the next reading.
function sample(state, raw, at) {
    const read = parse(raw);
    if (!read)
        return null;
    const interfaces = {};
    let epoch = state.epoch;
    for (const name of Object.keys(read)) {
        if (name === "lo")
            continue;
        const now = read[name];
        const old = state.interfaces[name];
        const gap = old ? at - old.at : 0;
        const follows = !!old && gap > 0 && gap <= MAX_GAP_MS && now.rx >= old.rx && now.tx >= old.tx;
        interfaces[name] = {
            rx: now.rx, tx: now.tx, at: at,
            epoch: follows ? old.epoch : ++epoch,
            rxRate: follows ? (now.rx - old.rx) * 1000 / gap : 0,
            txRate: follows ? (now.tx - old.tx) * 1000 / gap : 0
        };
    }
    return total(Object.assign({}, state, { interfaces: interfaces, epoch: epoch }));
}

// "name kind" per line.
function classify(state, text) {
    let kinds = {};
    try {
        kinds = JSON.parse(text) || {};
    } catch (error) {
        // No answer: every interface stays without a kind, and says so.
    }
    return total(Object.assign({}, state, { kinds: kinds }));
}

function names(state, counted) {
    return Object.keys(state.interfaces).filter(name => counts(state.kinds[name] || "") === counted).sort();
}
