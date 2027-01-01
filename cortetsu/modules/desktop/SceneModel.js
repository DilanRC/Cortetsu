.pragma library
.import "DesktopLayout.js" as DesktopLayout
.import "../HubLayout.js" as HubLayout
.import "../ScreenPrefs.js" as ScreenPrefs
.import "../../services/StoredFile.js" as Stored

// Scenes: what goes where on each monitor, by role and not by connector. Pure
// functions; services/DesktopScenes.qml owns the file, the preview and the
// single undo step.
//
// A scene refers to widgets and never holds their contents: the text of a
// note, a path, a command, an account and the identity of a monitor stay out
// of it, so an exported file can be handed to somebody else as it is.
//
// Library: { schema, scenes: [scene], local: { roles: { role: screenKey }, lists: { id: wallpaperList }, applied: { id, missing } } }
// Scene:   { schema, id, label, theme, outputs: [{ role, widgets, hub }], missingOutput }
// `local` (which monitor plays each role, the projects that propose a scene)
// belongs to this machine and is never exported. What the root or `local` say
// that is not named here stays where it was and goes back with the library.

var SCHEMA = 1;
var FORMAT = "cortetsu-scene";
var MAX_SCENES = 32;
var MAX_BYTES = 128 * 1024;
var MAX_LABEL = 60;
var ROLES = ["internal", "external-1", "external-2", "external-3"];

function cleanLabel(value) {
    return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, MAX_LABEL).trim() : "";
}

function validId(value) {
    return typeof value === "string" && /^scene-[0-9a-z]{4,32}$/.test(value);
}

function newId() {
    return "scene-" + Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
}

function cleanHub(raw) {
    var order = raw && typeof raw === "object" ? HubLayout.order(raw.order) : null;
    return order ? { order: order, hidden: HubLayout.hidden(raw.hidden) } : null;
}

// Whether `raw` lost nothing on its way to `scene`. The order in which the
// hidden parts are written means nothing: 7.0 kept the one it was given.
function whole(raw, scene) {
    var sorted = function (value) {
        var copy = JSON.parse(JSON.stringify(value));
        (Array.isArray(copy.outputs) ? copy.outputs : []).forEach(function (o) {
            if (o && o.hub && Array.isArray(o.hub.hidden))
                o.hub.hidden.sort();
        });
        return copy;
    };
    return Stored.kept(sorted(raw), sorted(scene));
}

function cleanWidget(raw) {
    if (!raw || typeof raw !== "object" || typeof raw.ref !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(raw.ref)
            || typeof raw.type !== "string" || !/^[a-z][a-z0-9-]{0,31}$/.test(raw.type) || !DesktopLayout.validAnchor(raw.anchor))
        return null;
    var offset = Array.isArray(raw.offset) ? raw.offset : [];
    if (offset.length !== 2 || !offset.every(function (n) { return typeof n === "number" && isFinite(n) && Math.abs(n) <= 16384; }))
        return null;
    var out = { ref: raw.ref, type: raw.type, anchor: raw.anchor, offset: offset.map(Math.round),
        size: DesktopLayout.sizes.indexOf(raw.size) >= 0 ? raw.size : "m" };
    if (raw.hidden === true)
        out.hidden = true;
    if (raw.type === "clock") {
        out.showDate = raw.showDate !== false;
        if (DesktopLayout.faces.indexOf(raw.face) > 0)
            out.face = raw.face;
    }
    if (raw.type === "weather" && raw.hours === true)
        out.hours = true;
    return out;
}

// A scene with only the fields named here, or null.
function clean(raw) {
    if (!raw || typeof raw !== "object" || raw.schema !== SCHEMA || !Array.isArray(raw.outputs))
        return null;
    var label = cleanLabel(raw.label);
    var refs = {}, roles = {};
    var outputs = [];
    raw.outputs.forEach(function (item) {
        if (!item || ROLES.indexOf(item.role) < 0 || roles[item.role])
            return;
        roles[item.role] = true;
        var widgets = (Array.isArray(item.widgets) ? item.widgets : []).map(cleanWidget).filter(function (w) {
            if (!w || refs[w.ref])
                return false;
            refs[w.ref] = true;
            return true;
        }).slice(0, DesktopLayout.maxWidgets);
        outputs.push({ role: item.role, widgets: widgets, hub: cleanHub(item.hub) });
    });
    if (!label || outputs.length === 0)
        return null;
    return { schema: SCHEMA, id: validId(raw.id) ? raw.id : newId(), label: label,
        theme: typeof raw.theme === "string" && /^[a-z0-9-]{1,40}$/.test(raw.theme) ? raw.theme : "",
        outputs: outputs, missingOutput: "keep-template" };
}

function emptyLibrary() {
    return { schema: SCHEMA, scenes: [], local: { roles: {}, projects: {}, lists: {}, applied: { id: "", missing: [] } } };
}

// The links of this machine: { local, lost }. `lost` counts those that cannot
// be a link of any version so far. One to a scene that was removed is not
// among them: 7.0 left them behind, and they just go.
function readLocal(raw, scenes) {
    var out = Object.assign(emptyLibrary().local, Stored.rest(raw, ["roles", "projects", "lists", "applied"])), lost = 0;
    var has = function (id) { return scenes.some(function (s) { return s.id === id; }); };
    var each = function (part, good, keep) {
        Object.keys(raw[part] || {}).forEach(function (key) {
            var value = raw[part][key];
            if (key === "__proto__" || !good(key, value))
                lost++;
            else if (keep(key, value))
                out[part][key] = value;
        });
    };
    // A role nobody here plays yet is another version's, and harms nobody. One
    // with no name is a monitor that did not say its own: nothing is lost.
    each("roles", function (role, key) { return typeof key === "string" && key.length <= 200; }, function (role, key) { return key !== ""; });
    var projects = 0;
    each("projects", function (path, id) { return path[0] === "/" && path.length <= 4096 && validId(id) && (!has(id) || ++projects <= MAX_SCENES); }, function (path, id) { return has(id); });
    each("lists", function (id, list) { return validId(id) && typeof list === "string" && /^((folder|label):.{1,255})?$/.test(list); }, has);
    var applied = raw.applied;
    if (applied) {
        var missing = applied.missing === undefined ? [] : applied.missing;
        if (applied.id !== undefined && applied.id !== "" && !validId(applied.id) || !Array.isArray(missing) || !missing.every(function (r) { return ROLES.indexOf(r) >= 0; })
                || Object.keys(applied).some(function (key) { return key !== "id" && key !== "missing"; }))
            lost++;
        if (has(applied.id))
            out.applied = { id: applied.id, missing: (Array.isArray(missing) ? missing : []).filter(function (r) { return ROLES.indexOf(r) >= 0; }) };
    }
    return { local: out, lost: lost };
}

// { library, state, reason, omitted, adjusted, notes }, as RuleModel.parse():
// only "ok" is all there was, and only then may the file be written over.
function parseLibrary(text) {
    var opened = Stored.open(text, SCHEMA);
    var data = opened.data;
    if (opened.state === "ok" && !Array.isArray(data.scenes))
        opened = { state: "broken", reason: "list", data: null };
    else if (opened.state === "ok" && ![data.local].concat(["roles", "projects", "lists", "applied"].map(function (k) { return (data.local || {})[k]; })).every(function (v) {
        return v === undefined || !!v && typeof v === "object" && !Array.isArray(v);
    }))
        opened = { state: "broken", reason: "local", data: null };
    if (opened.state !== "ok")
        return Object.assign({ library: emptyLibrary() }, Stored.result(opened.state, opened.reason, []));
    var out = Object.assign(emptyLibrary(), Stored.rest(data, ["schema", "scenes", "local"])), seen = Object.create(null), notes = [];
    data.scenes.forEach(function (raw, at) {
        var scene = clean(raw);
        var reason = !scene ? "invalid" : seen[scene.id] ? "duplicate" : out.scenes.length >= MAX_SCENES ? "too-many" : "";
        if (!reason) {
            seen[scene.id] = true;
            out.scenes.push(scene);
            if (!whole(Object.assign({}, raw, { label: raw.label.trim() }), scene))
                reason = "adjusted";
        }
        if (reason)
            notes.push({ at: at, reason: reason });
    });
    var links = readLocal(data.local || {}, out.scenes);
    out.local = links.local;
    var odd = [data, data.local || {}].filter(function (part) { return Object.keys(part).indexOf("__proto__") >= 0; }).length;
    for (var i = 0; i < links.lost + odd; i++)
        notes.push({ at: -1, reason: "link" });
    return Object.assign({ library: out }, Stored.result("ok", "", notes));
}

// --- Which monitor plays which role ---------------------------------------

function isInternal(name) {
    return /^(eDP|LVDS|DSI)/i.test(String(name || ""));
}

// outputs: [{ name, key }]. `choice` { role: name } is what the user just
// picked and wins. { assign: { role: name }, ask: [role], missing: [role] }.
// Two monitors that say the same about themselves are never told apart by
// guessing, and neither is one this machine never had in that role when it
// knew another.
function resolveRoles(roles, outputs, known, choice) {
    var out = { assign: {}, ask: [], missing: [] };
    var free = outputs.map(function (o) { return o.name; });
    var take = function (role, name) {
        out.assign[role] = name;
        free = free.filter(function (n) { return n !== name; });
    };
    var pending = [];
    roles.forEach(function (role) {
        if (choice && free.indexOf(choice[role]) >= 0)
            take(role, choice[role]);
        else
            pending.push(role);
    });
    pending = pending.filter(function (role) {
        if (role !== "internal")
            return true;
        var inside = free.filter(isInternal);
        if (inside.length === 1)
            take(role, inside[0]);
        else
            out[inside.length ? "ask" : "missing"].push(role);
        return false;
    });
    pending = pending.filter(function (role) {
        var same = outputs.filter(function (o) { return known && known[role] && o.key === known[role]; });
        if (same.length === 1 && free.indexOf(same[0].name) >= 0) {
            take(role, same[0].name);
            return false;
        }
        return true;
    });
    var outside = free.filter(function (n) { return !isInternal(n); });
    pending.forEach(function (role) {
        if (outside.length === 0)
            out.missing.push(role);
        else if (pending.length === 1 && outside.length === 1 && !(known && known[role]))
            take(role, outside[0]);
        else
            out.ask.push(role);
    });
    return out;
}

// The role each connected output has when a scene is saved.
function rolesFor(outputs, known) {
    var out = {}, used = {};
    var give = function (name, role) { out[name] = role; used[role] = true; };
    outputs.forEach(function (o) { if (isInternal(o.name) && !used.internal) give(o.name, "internal"); });
    var rest = outputs.filter(function (o) { return !out[o.name]; });
    ROLES.slice(1).forEach(function (role) {
        var same = rest.filter(function (o) { return known && known[role] === o.key; });
        if (same.length === 1 && !out[same[0].name])
            give(same[0].name, role);
    });
    rest.forEach(function (o) {
        var role = ROLES.slice(1).find(function (r) { return !used[r]; });
        if (!out[o.name] && role)
            give(o.name, role);
    });
    return out;
}

// --- Saving and applying ----------------------------------------------------

function sceneWidget(item, output) {
    var a = DesktopLayout.area(output.width, output.height, output.reserved);
    var at = DesktopLayout.anchorOf(DesktopLayout.rectFor(item, output.width, output.height, output.reserved), a, item.anchor);
    return cleanWidget(Object.assign({}, item, { ref: item.id, anchor: at.anchor, offset: [at.dx, at.dy] }));
}

// outputs: [{ name, key, width, height, reserved, hub }]
function capture(label, id, theme, outputs, items, known) {
    var roles = rolesFor(outputs, known);
    return clean({ schema: SCHEMA, id: id, label: label, theme: theme,
        outputs: outputs.filter(function (o) { return roles[o.name]; }).map(function (o) {
            return { role: roles[o.name], hub: o.hub, widgets: items.filter(function (item) {
                return item.screen === o.name || (!item.screen && o === outputs[0]);
            }).map(function (item) { return sceneWidget(item, o); }) };
        }) });
}

function overlaps(a, b) {
    return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

function same(a, b) {
    return JSON.stringify(a) === JSON.stringify(b);
}

// What applying `scene` would do, without doing it. ctx: { outputs, items,
// known, choice, available(type) }. Every widget that is not in the scene on
// a monitor it covers is hidden, not removed: a note keeps its text.
function plan(scene, ctx) {
    var roles = resolveRoles(scene.outputs.map(function (o) { return o.role; }), ctx.outputs, ctx.known, ctx.choice);
    var next = ctx.items.slice();
    var out = { id: scene.id, assign: roles.assign, ask: roles.ask, missing: roles.missing, changes: [], omitted: [], conflicts: [], boxes: {}, hub: {}, items: next };
    var placed = {};
    scene.outputs.forEach(function (part) {
        var output = ctx.outputs.find(function (o) { return o.name === roles.assign[part.role]; });
        if (!output)
            return;
        var a = DesktopLayout.area(output.width, output.height, output.reserved);
        var boxes = [];
        part.widgets.forEach(function (w) {
            if (!DesktopLayout.validType(w.type) || !ctx.available(w.type)) {
                out.omitted.push({ ref: w.ref, type: w.type, output: output.name, reason: DesktopLayout.validType(w.type) ? "unavailable" : "unknown" });
                return;
            }
            var index = next.findIndex(function (item) { return item.id === w.ref; });
            if (index >= 0 && next[index].type !== w.type) {
                out.omitted.push({ ref: w.ref, type: w.type, output: output.name, reason: "taken" });
                return;
            }
            if (index < 0 && next.length >= DesktopLayout.maxWidgets) {
                out.omitted.push({ ref: w.ref, type: w.type, output: output.name, reason: "full" });
                return;
            }
            // It keeps its size if it fits; if not, the largest that does.
            var size = DesktopLayout.sizes.slice(0, DesktopLayout.sizes.indexOf(w.size) + 1).reverse().find(function (s) {
                var box = DesktopLayout.sizeOf(Object.assign({}, w, { size: s }));
                return box.w <= a.x1 - a.x0 && box.h <= a.y1 - a.y0;
            });
            if (!size) {
                out.omitted.push({ ref: w.ref, type: w.type, output: output.name, reason: "no-room" });
                return;
            }
            var was = index >= 0 ? next[index] : null;
            var options = { showDate: w.showDate, face: w.face, hours: w.hours, hidden: w.hidden };
            var draft = Object.assign({}, was || {}, options, { id: w.ref, type: w.type, screen: output.name, size: size, anchor: w.anchor, dx: w.offset[0], dy: w.offset[1] });
            var rect = DesktopLayout.rectFor(draft, output.width, output.height, output.reserved);
            // The centre too: a generation that does not know anchors reads it.
            Object.assign(draft, DesktopLayout.centreFor(rect, output.width, output.height));
            var item = DesktopLayout.sanitise(draft);
            if (was)
                next[index] = item;
            else
                next.push(item);
            placed[w.ref] = true;
            if (!item.hidden) {
                boxes.forEach(function (other) {
                    if (overlaps(other, rect))
                        out.conflicts.push({ a: other.type, b: w.type, output: output.name });
                });
                boxes.push(Object.assign({ type: w.type, id: w.ref }, rect));
            }
            var before = was ? DesktopLayout.rectFor(was, output.width, output.height, output.reserved) : null;
            if (!was)
                out.changes.push({ kind: "add", id: w.ref, type: w.type, output: output.name });
            else if (was.screen !== output.name || !same(before, rect) || (was.hidden === true) !== (item.hidden === true) || was.face !== item.face
                    || was.hours !== item.hours || was.showDate !== item.showDate)
                out.changes.push({ kind: item.hidden && !was.hidden ? "conceal" : !item.hidden && was.hidden ? "show" : "move", id: w.ref, type: w.type, output: output.name });
            if (size !== w.size)
                out.changes.push({ kind: "shrink", id: w.ref, type: w.type, output: output.name });
        });
        next.forEach(function (item, i) {
            if (!placed[item.id] && !item.hidden && (item.screen === output.name || (!item.screen && output === ctx.outputs[0]))) {
                next[i] = Object.assign({}, item, { hidden: true });
                out.changes.push({ kind: "conceal", id: item.id, type: item.type, output: output.name });
            }
        });
        out.boxes[output.name] = boxes;
        if (part.hub && !same(part.hub, output.hub)) {
            out.hub[output.name] = part.hub;
            out.changes.push({ kind: "hub", output: output.name });
        }
    });
    return out;
}

// --- One step, there and back -----------------------------------------------
//
// A step holds only the values a scene wrote, before and after, so it can be
// kept on disk: never the text of a note nor a list of what else there was.
//   { id, label, widgets: [{ id, before, after }], hub: [{ key, name, label, path, before, after }], list, link }
// `link`, what the library says of it: { before, after, roles }, the scene that
// was applied, the one that will be, and the monitors it learns. 7.1 writes
// none and does not look at it.
// Preferences here are { items, screens, list }.

var LAYOUT = ["type", "screen", "cx", "cy", "size", "anchor", "dx", "dy", "hidden", "showDate", "face", "hours"];

function layoutOf(item) {
    var out = {};
    LAYOUT.forEach(function (key) {
        if (item[key] !== undefined)
            out[key] = item[key];
    });
    return out;
}

function stepOf(id, label, before, after, hub) {
    var step = { id: id, label: label, widgets: [], hub: hub.filter(function (c) { return c.before !== c.after; }) };
    after.items.forEach(function (item) {
        var was = before.items.find(function (x) { return x.id === item.id; });
        if (!was || !same(layoutOf(was), layoutOf(item)))
            step.widgets.push({ id: item.id, before: was ? layoutOf(was) : null, after: layoutOf(item) });
    });
    if (before.list !== after.list)
        step.list = { before: before.list, after: after.list };
    return step;
}

function isApplied(raw) {
    return !!raw && typeof raw === "object" && (raw.id === "" || validId(raw.id)) && Array.isArray(raw.missing) && raw.missing.every(function (r) { return ROLES.indexOf(r) >= 0; });
}

function cleanLink(raw) {
    if (!raw || typeof raw !== "object" || !isApplied(raw.before) || !isApplied(raw.after))
        return undefined;
    var roles = {};
    ROLES.forEach(function (role) {
        if (raw.roles && typeof raw.roles[role] === "string" && raw.roles[role] && raw.roles[role].length <= 200)
            roles[role] = raw.roles[role];
    });
    var side = function (v) { return { id: v.id, missing: v.missing }; };
    return { before: side(raw.before), after: side(raw.after), roles: roles };
}

// A step read from a file, or null.
function cleanStep(raw) {
    var plain = function (v) { return !!v && typeof v === "object" && !Array.isArray(v); };
    if (!plain(raw) || !validId(raw.id) || !Array.isArray(raw.widgets) || !Array.isArray(raw.hub))
        return null;
    var good = raw.widgets.every(function (w) {
        return plain(w) && typeof w.id === "string" && plain(w.after) && DesktopLayout.validType(w.after.type) && (w.before === null || plain(w.before) && w.before.type === w.after.type);
    }) && raw.hub.every(function (c) {
        return plain(c) && typeof c.key === "string" && c.key && (c.path === "bottomHub.order" || c.path === "bottomHub.hidden") && typeof c.after === "string"
            && (c.before === undefined || typeof c.before === "string");
    }) && (raw.list === undefined || plain(raw.list) && typeof raw.list.before === "string" && typeof raw.list.after === "string");
    if (!good)
        return null;
    return { id: raw.id, label: cleanLabel(raw.label), list: raw.list, link: cleanLink(raw.link),
        widgets: raw.widgets.map(function (w) { return { id: w.id, before: w.before ? layoutOf(w.before) : null, after: layoutOf(w.after) }; }), hub: raw.hub };
}

// Every value of the step as { held: "before"|"after"|"other" }.
function values(prefs, step) {
    var held = function (now, change) {
        return same(now, change.after) ? "after" : same(now, change.before) ? "before" : "other";
    };
    return step.widgets.map(function (w) {
        var item = prefs.items.find(function (x) { return x.id === w.id; });
        // Something written in a widget the scene added makes it the user's.
        return item && !w.before && item.text ? "other" : held(item ? layoutOf(item) : null, w);
    }).concat(step.hub.map(function (c) { return held(ScreenPrefs.override(prefs.screens, c.key, c.path), c); }),
        step.list ? [held(prefs.list, step.list)] : []);
}

// Which side of the step the preferences are on: "after", "before", "mixed"
// when somebody changed part of it since, or "none": it moves nothing there,
// so they say nothing of whether it was done.
function sideOf(prefs, step) {
    var all = values(prefs, step);
    if (all.length === 0)
        return "none";
    return all.every(function (v) { return v === "after"; }) ? "after" : all.every(function (v) { return v === "before"; }) ? "before" : "mixed";
}

// The preferences with the step taken to one side ("before" undoes it). Only
// what still holds the other side moves.
function give(prefs, step, side) {
    var other = side === "before" ? "after" : "before";
    var held = values(prefs, step), at = 0;
    var out = { items: prefs.items.slice(), screens: prefs.screens, list: prefs.list };
    step.widgets.forEach(function (w) {
        if (held[at++] !== other)
            return;
        var index = out.items.findIndex(function (x) { return x.id === w.id; });
        if (!w[side]) {
            out.items.splice(index, 1);
            return;
        }
        var item = DesktopLayout.sanitise(Object.assign({ id: w.id }, index >= 0 && out.items[index].text ? { text: out.items[index].text } : {}, w[side]));
        if (index >= 0)
            out.items[index] = item;
        else
            out.items.push(item);
    });
    step.hub.forEach(function (c) {
        if (held[at++] === other)
            out.screens = ScreenPrefs.withValue(out.screens, c.key, c.path, c[side], c);
    });
    if (step.list && held[at] === other)
        out.list = step.list[side];
    return out;
}

// What to do with a change that was cut, from what both files say now. It
// depends on nothing else, so asking again after another cut says the same.
//   kind: "apply" | "undo"; side: sideOf(); applied: the library's scene id
// { ask, applied, undo }: ask the user; what the library must say, or null to
// leave it; and whether the step can still be taken back.
function settleCut(kind, step, side, applied) {
    var link = step.link, none = { id: "", missing: [] };
    var before = link ? link.before : none, after = link ? link.after : { id: step.id, missing: [] };
    if (side === "mixed")
        return { ask: true, applied: null, undo: false };
    // It moves nothing and its writer (7.1) did not say what it linked.
    if (side === "none" && !link)
        return { ask: false, applied: kind === "undo" && applied === step.id ? none : null, undo: kind === "apply" && applied === step.id };
    var done = kind === "apply" ? side !== "before" : side === "after";
    var want = done ? after : before, other = done ? before : after;
    // The library goes last: ahead of the preferences, somebody else moved one.
    if (link && applied === other.id && applied !== want.id && (kind === "apply" ? side === "before" : side === "after"))
        return { ask: true, applied: null, undo: false };
    // Neither: the library was changed since, and that stays.
    var theirs = link ? applied !== want.id && applied !== other.id : !done && applied !== step.id;
    return { ask: false, applied: theirs ? null : want, undo: done };
}

// --- Exchange -----------------------------------------------------------------

function exportText(scene) {
    return JSON.stringify(Object.assign({ format: FORMAT }, clean(scene)), null, 2) + "\n";
}

// { scene, error, dropped, adjusted, named }. The scene always gets an id of
// its own when the library already has that one. dropped: the widgets that are
// not understood; adjusted: something else was left out or put right; named:
// another scene here is called the same, and both stay.
function importText(text, library) {
    var fail = function (error) { return { scene: null, error: error }; };
    if (typeof text !== "string" || !text.trim())
        return fail("empty");
    if (text.length > MAX_BYTES)
        return fail("large");
    var data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return fail("json");
    }
    if (!data || data.format !== FORMAT)
        return fail("format");
    if (typeof data.schema === "number" && data.schema > SCHEMA)
        return fail("future");
    var scene = clean(data);
    if (!scene)
        return fail("content");
    if (library.scenes.length >= MAX_SCENES)
        return fail("full");
    var count = function (outputs) {
        return outputs.reduce(function (n, o) { return n + (o && Array.isArray(o.widgets) ? o.widgets.length : 0); }, 0);
    };
    var dropped = count(data.outputs) - count(scene.outputs);
    delete data.format;
    var adjusted = dropped === 0 && !whole(data, scene);
    if (library.scenes.some(function (s) { return s.id === scene.id; }))
        scene.id = newId();
    return { scene: scene, error: "", dropped: dropped, adjusted: adjusted,
        named: library.scenes.some(function (s) { return s.label === scene.label; }) };
}

// Differences between two scenes, by role and widget.
function compare(a, b) {
    var out = [];
    ROLES.forEach(function (role) {
        var one = a.outputs.find(function (o) { return o.role === role; });
        var two = b.outputs.find(function (o) { return o.role === role; });
        if (!one && !two)
            return;
        if (!one || !two) {
            out.push({ role: role, kind: one ? "only-first" : "only-second" });
            return;
        }
        one.widgets.forEach(function (w) {
            var other = two.widgets.find(function (x) { return x.ref === w.ref; });
            if (!other)
                out.push({ role: role, kind: "removed", type: w.type });
            else if (!same(w, other))
                out.push({ role: role, kind: "changed", type: w.type });
        });
        two.widgets.forEach(function (w) {
            if (!one.widgets.some(function (x) { return x.ref === w.ref; }))
                out.push({ role: role, kind: "added", type: w.type });
        });
        if (!same(one.hub, two.hub))
            out.push({ role: role, kind: "hub" });
    });
    return out;
}
