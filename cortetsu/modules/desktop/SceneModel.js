.pragma library
.import "DesktopLayout.js" as DesktopLayout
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
// belongs to this machine and is never exported.

var SCHEMA = 1;
var FORMAT = "cortetsu-scene";
var MAX_SCENES = 32;
var MAX_BYTES = 128 * 1024;
var MAX_LABEL = 60;
var ROLES = ["internal", "external-1", "external-2", "external-3"];
var HUB_GROUPS = ["core", "apps", "system"];
var HUB_PARTS = ["mode", "apps", "tray", "status", "media"];

function cleanLabel(value) {
    return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, MAX_LABEL) : "";
}

function validId(value) {
    return typeof value === "string" && /^scene-[0-9a-z]{4,32}$/.test(value);
}

function newId() {
    return "scene-" + Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
}

function cleanHub(raw) {
    if (!raw || typeof raw !== "object")
        return null;
    var order = Array.isArray(raw.order) ? raw.order.filter(function (g) { return HUB_GROUPS.indexOf(g) >= 0; }) : [];
    if (order.length !== 3 || new Set(order).size !== 3)
        return null;
    var hidden = (Array.isArray(raw.hidden) ? raw.hidden : []).filter(function (p, i, all) { return HUB_PARTS.indexOf(p) >= 0 && all.indexOf(p) === i; });
    // The way back to Settings stays: a Hub without these two has no entry.
    if (hidden.indexOf("mode") >= 0 && hidden.indexOf("status") >= 0)
        hidden = hidden.filter(function (p) { return p !== "status"; });
    return { order: order, hidden: hidden };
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
    var out = emptyLibrary(), seen = {}, notes = [];
    data.scenes.forEach(function (raw, at) {
        var scene = clean(raw);
        var reason = !scene ? "invalid" : seen[scene.id] ? "duplicate" : out.scenes.length >= MAX_SCENES ? "too-many" : "";
        if (!reason) {
            seen[scene.id] = true;
            out.scenes.push(scene);
            if (!Stored.kept(raw, scene))
                reason = "adjusted";
        }
        if (reason)
            notes.push({ at: at, reason: reason });
    });
    var local = data.local || {};
    ROLES.forEach(function (role) {
        var key = local.roles ? local.roles[role] : undefined;
        if (typeof key === "string" && key && key.length <= 200)
            out.local.roles[role] = key;
    });
    Object.keys(local.projects && typeof local.projects === "object" ? local.projects : {}).slice(0, MAX_SCENES).forEach(function (path) {
        if (path[0] === "/" && path.length <= 4096 && seen[local.projects[path]])
            out.local.projects[path] = local.projects[path];
    });
    Object.keys(local.lists && typeof local.lists === "object" ? local.lists : {}).forEach(function (id) {
        if (seen[id] && typeof local.lists[id] === "string" && /^((folder|label):.{1,255})?$/.test(local.lists[id]))
            out.local.lists[id] = local.lists[id];
    });
    if (local.applied && seen[local.applied.id])
        out.local.applied = { id: local.applied.id, missing: (Array.isArray(local.applied.missing) ? local.applied.missing : []).filter(function (r) { return ROLES.indexOf(r) >= 0; }) };
    // A project or a list of a scene that was removed is not damage: 7.0 left
    // them behind.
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

// One step back: what still holds the value the scene wrote returns to what it
// was; anything changed since by hand or by another program stays.
function undo(items, before, after) {
    var find = function (list, id) { return list.find(function (item) { return item.id === id; }); };
    var out = [];
    items.forEach(function (item) {
        var wrote = find(after, item.id), was = find(before, item.id);
        if (!wrote || !same(wrote, item))
            out.push(item);
        else if (was)
            out.push(was);
    });
    return out;
}

// --- Exchange -----------------------------------------------------------------

function exportText(scene) {
    return JSON.stringify(Object.assign({ format: FORMAT }, clean(scene)), null, 2) + "\n";
}

// { scene, error }. The scene always gets an id of its own when the library
// already has that one.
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
    if (library.scenes.some(function (s) { return s.id === scene.id; }))
        scene.id = newId();
    return { scene: scene, error: "" };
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
