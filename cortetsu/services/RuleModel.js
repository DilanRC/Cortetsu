.pragma library
.import "StoredFile.js" as Stored

// Rules: when something happens, and only if, do one of the known actions.
// Pure functions. services/CortetsuRules.qml feeds them the real events and
// Ajustes feeds them examples: both go through step(), so what the simulation
// says is what would run.
//
// Rule: { id, name, enabled, trigger, below, conditions: [{ kind, value, not }],
//         actions: [{ kind, value }], priority, minSeconds }
// A condition with `not` is an exception. An action nobody here knows leaves
// the rule off: it is kept in the file and never run.

var SCHEMA = 1;
var MAX_RULES = 24;
var MAX_CHAIN = 8;

var TRIGGERS = ["power-disconnected", "power-connected", "battery-low", "game-started", "game-ended", "context-changed", "monitor-added", "monitor-removed"];
var CONDITIONS = {
    onBattery: function (v) { return typeof v === "boolean"; },
    gameRunning: function (v) { return typeof v === "boolean"; },
    externalMonitor: function (v) { return typeof v === "boolean"; },
    context: function (v) { return typeof v === "string" && /^[a-z0-9-]{0,40}$/.test(v); },
    // "22:00-07:00"; it may cross midnight.
    time: function (v) { return typeof v === "string" && /^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$/.test(v); }
};
// `domain`: the automation coordinator's own; while it is on there, the rule
// leaves it alone (ContextModel.js does the same).
var ACTIONS = {
    context: { valid: function (v) { return typeof v === "string" && /^[a-z0-9-]{0,40}$/.test(v); } },
    dnd: { valid: function (v) { return typeof v === "boolean"; }, domain: "notifications" },
    gameMode: { valid: function (v) { return typeof v === "boolean"; }, domain: "gamemode" },
    powerProfile: { valid: function (v) { return ["power-saver", "balanced", "performance"].indexOf(v) >= 0; }, domain: "power" },
    scene: { valid: function (v) { return typeof v === "string" && /^scene-[0-9a-z]{4,32}$/.test(v); } },
    notice: { valid: function (v) { return typeof v === "string" && v.trim().length > 0 && v.length <= 120; } }
};

function clamp(value, low, high, fallback) {
    return typeof value === "number" && isFinite(value) ? Math.max(low, Math.min(high, Math.round(value))) : fallback;
}

function newId(rules) {
    var n = 1;
    while (rules.some(function (rule) { return rule.id === "rule-" + n; }))
        n++;
    return "rule-" + n;
}

// Only what is named here. `unknown` counts what this version cannot do.
function clean(raw, id) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return null;
    var name = typeof raw.name === "string" ? raw.name.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, 48).trim() : "";
    if (!name)
        return null;
    var unknown = TRIGGERS.indexOf(raw.trigger) < 0 ? 1 : 0;
    var kinds = {};
    var conditions = (Array.isArray(raw.conditions) ? raw.conditions : []).filter(function (c) {
        var good = c && CONDITIONS.hasOwnProperty(c.kind) && CONDITIONS[c.kind](c.value) && !kinds[c.kind];
        if (good)
            kinds[c.kind] = true;
        else
            unknown++;
        return good;
    }).map(function (c) { return { kind: c.kind, value: c.value, not: c.not === true }; });
    var done = {};
    var actions = (Array.isArray(raw.actions) ? raw.actions : []).filter(function (a) {
        var good = a && ACTIONS.hasOwnProperty(a.kind) && ACTIONS[a.kind].valid(a.value) && !done[a.kind];
        if (good)
            done[a.kind] = true;
        else
            unknown++;
        return good;
    }).map(function (a) { return { kind: a.kind, value: a.value }; });
    return { id: id, name: name, enabled: raw.enabled === true && unknown === 0 && actions.length > 0,
        trigger: TRIGGERS.indexOf(raw.trigger) >= 0 ? raw.trigger : TRIGGERS[0],
        below: clamp(raw.below, 5, 95, 20), conditions: conditions, actions: actions,
        priority: clamp(raw.priority, 0, 100, 50), minSeconds: clamp(raw.minSeconds, 5, 86400, 60), unknown: unknown };
}

// The id of each entry. Every id the file brings is taken before a new one is
// given out. One that is repeated belongs to the rule this version does not
// understand, which goes back as it came; if not, to the first. Two of those
// with the same id cannot be told apart: only the first has a place (null).
function identities(list) {
    var said = list.map(function (raw) { return raw && typeof raw === "object" && typeof raw.id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(raw.id) ? raw.id : ""; });
    var opaque = list.map(function (raw) { var rule = clean(raw, "x"); return !!rule && rule.unknown > 0; });
    var taken = said.filter(Boolean).map(function (id) { return { id: id }; });
    return said.map(function (id, at) {
        var mine = id && (opaque[at] || /^rule-[0-9]{1,6}$/.test(id));
        var owner = said.findIndex(function (other, i) { return other === id && opaque[i]; });
        if (mine && (owner < 0 ? said.indexOf(id) : owner) === at)
            return id;
        if (id && opaque[at])
            return null;
        var made = newId(taken);
        taken.push({ id: made });
        return made;
    });
}

// { rules, rest, state, reason, omitted, adjusted, notes }. "ok" is the only state
// in which `rules` is all there was; in "partial" it is what could be read, off.
// "empty", "broken" and "future" have none. A file that does not exist is the
// caller's to know: it starts with no rules.
function parse(text) {
    var opened = Stored.open(text, SCHEMA);
    if (opened.state === "ok" && !Array.isArray(opened.data.rules))
        opened = { state: "broken", reason: "list", data: null };
    if (opened.state !== "ok")
        return Object.assign({ rules: [], rest: {} }, Stored.result(opened.state, opened.reason, []));
    var rules = [], notes = [], list = opened.data.rules, ids = identities(list);
    // One that is not a plain name could not be given back.
    if (Object.keys(opened.data).indexOf("__proto__") >= 0)
        notes.push({ at: -1, reason: "invalid" });
    list.forEach(function (raw, at) {
        var note = function (reason) { notes.push({ at: at, reason: reason }); };
        if (rules.length >= MAX_RULES)
            return note("too-many");
        var id = ids[at];
        if (id === null)
            return note("conflict");
        var rule = clean(raw, id);
        if (!rule)
            return note("invalid");
        // Kept as it came, to give it back whole to a version that knows it.
        if (rule.unknown > 0)
            rule.raw = raw;
        else if (id !== raw.id || !Stored.kept(Object.assign({}, raw, { name: raw.name.trim() }), rule))
            note(id !== raw.id && list.some(function (r, i) { return i !== at && !!r && r.id === raw.id && ids[i] === raw.id; }) ? "duplicate" : "adjusted");
        rules.push(rule);
    });
    if (notes.length > 0)
        rules.forEach(function (rule) { rule.enabled = false; });
    return Object.assign({ rules: rules, rest: Stored.rest(opened.data, ["schema", "rules"]) }, Stored.result("ok", "", notes));
}

function stringify(rules, rest) {
    return JSON.stringify(Object.assign({ schema: SCHEMA, rules: rules.map(function (rule) {
        if (rule.raw)
            return rule.raw;
        var out = Object.assign({}, rule);
        delete out.unknown;
        return out;
    }) }, rest), null, 2) + "\n";
}

function minutes(text) {
    var parts = text.split(":");
    return Number(parts[0]) * 60 + Number(parts[1]);
}

// true, false, or null when the fact it needs is not known.
function holds(condition, facts) {
    var known;
    if (condition.kind === "time") {
        if (typeof facts.minute !== "number")
            return null;
        var range = condition.value.split("-").map(minutes);
        known = range[0] <= range[1] ? facts.minute >= range[0] && facts.minute < range[1]
            : facts.minute >= range[0] || facts.minute < range[1];
    } else {
        if (facts[condition.kind] === undefined || facts[condition.kind] === null)
            return null;
        known = facts[condition.kind] === condition.value;
    }
    return condition.not ? !known : known;
}

// Whether `event` is the one the rule waits for. A level event says where it
// came from: only crossing the limit counts, not staying under it.
function triggered(rule, event) {
    if (rule.trigger !== event.kind)
        return false;
    if (rule.trigger !== "battery-low")
        return true;
    return typeof event.to === "number" && event.to >= 0 && event.to <= rule.below
        && !(typeof event.from === "number" && event.from >= 0 && event.from <= rule.below);
}

// Events that an action causes by itself.
function caused(action, facts) {
    return action.kind === "context" && action.value !== facts.context ? [{ kind: "context-changed" }] : [];
}

// One event. `last` { ruleId: ms } is when each rule last ran; `owned` the
// coordinator's domains; `chain` the rules that led here. Nothing is written:
// { run: [{ rule, kind, value }], notes: [{ rule, reason, detail }], last }.
function step(rules, event, facts, last, owned, now, chain) {
    var out = { run: [], notes: [], last: Object.assign({}, last) };
    var taken = {};
    rules.filter(function (rule) { return rule.enabled && triggered(rule, event); })
        .map(function (rule, index) { return { rule: rule, index: index }; })
        .sort(function (a, b) { return b.rule.priority - a.rule.priority || a.index - b.index; })
        .forEach(function (entry) {
            var rule = entry.rule;
            var note = function (reason, detail) { out.notes.push({ rule: rule.id, reason: reason, detail: detail || "" }); };
            if ((chain || []).indexOf(rule.id) >= 0 || (chain || []).length >= MAX_CHAIN) {
                note("own-cycle");
                return;
            }
            // A clock put back is not a reason to wait for ever.
            var since = now - (out.last[rule.id] || -Infinity);
            if (since >= 0 && since < rule.minSeconds * 1000) {
                note("too-soon");
                return;
            }
            var unknown = null, failed = null;
            rule.conditions.forEach(function (condition) {
                var state = holds(condition, facts);
                if (state === null)
                    unknown = unknown || condition.kind;
                else if (!state)
                    failed = failed || condition.kind;
            });
            if (failed || unknown) {
                note(failed ? "condition" : "unknown", failed || unknown);
                return;
            }
            out.last[rule.id] = now;
            rule.actions.forEach(function (action) {
                var domain = ACTIONS[action.kind].domain;
                if (domain && owned.indexOf(domain) >= 0)
                    note("owned", action.kind);
                else if (taken[action.kind] && action.kind !== "notice")
                    note("conflict", action.kind);
                else {
                    taken[action.kind] = true;
                    out.run.push({ rule: rule.id, kind: action.kind, value: action.value });
                }
            });
        });
    return out;
}

// Several events with their times, and what each one causes, without touching
// anything. events: [{ at, event, facts }].
function simulate(rules, events, owned) {
    var last = {}, lines = [];
    var play = function (event, facts, at, chain) {
        var result = step(rules, event, facts, last, owned, at, chain);
        last = result.last;
        lines.push({ at: at, event: event.kind, chain: chain.length, run: result.run, notes: result.notes });
        result.run.forEach(function (action) {
            caused(action, facts).forEach(function (next) {
                play(next, Object.assign({}, facts, { context: action.value }), at, chain.concat([action.rule]));
            });
        });
    };
    events.forEach(function (entry) { play(entry.event, entry.facts, entry.at, []); });
    return lines;
}

// Whether what a rule does can bring back what set it off, by itself or
// through the others that are on. Conditions are not looked at: a cycle that
// waits for the right moment is still one.
function cycle(rule, rules) {
    var others = rules.filter(function (r) { return r.enabled && r.id !== rule.id; }).concat([rule]);
    var seen = {}, queue = [rule];
    while (queue.length > 0) {
        var from = queue.shift();
        if (!from.actions.some(function (a) { return a.kind === "context"; }))
            continue;
        var next = others.filter(function (r) { return r.trigger === "context-changed"; });
        if (next.some(function (r) { return r.id === rule.id; }))
            return true;
        next.forEach(function (r) {
            if (!seen[r.id]) {
                seen[r.id] = true;
                queue.push(r);
            }
        });
    }
    return false;
}

// The event of a rule as it would come, three times in a second, and once
// more with the clock an hour back.
function examples(rule, facts, now) {
    var event = rule.trigger === "battery-low" ? { kind: rule.trigger, from: rule.below + 1, to: rule.below } : { kind: rule.trigger };
    var made = Object.assign({}, facts);
    if (rule.trigger === "power-disconnected" || rule.trigger === "battery-low")
        made.onBattery = facts.onBattery === undefined ? undefined : true;
    if (rule.trigger === "power-connected")
        made.onBattery = facts.onBattery === undefined ? undefined : false;
    if (rule.trigger === "game-started" || rule.trigger === "game-ended")
        made.gameRunning = rule.trigger === "game-started";
    return [0, 300, 900, -3600000].map(function (after) { return { at: now + after, event: event, facts: made }; });
}
