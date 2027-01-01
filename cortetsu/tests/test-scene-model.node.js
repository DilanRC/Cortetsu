#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const folder = `${__dirname}/../modules/desktop`;
const load = (name, extra, names) => {
    const context = { ...extra };
    vm.runInNewContext(fs.readFileSync(`${folder}/${name}`, "utf8").replace(/^\.(pragma|import).*$/gm, "")
        + `\nglobalThis.__exports = { ${names} };`, context);
    return context.__exports;
};
const L = load("DesktopLayout.js", {}, "validAnchor, validType, area, rectFor, centreFor, anchorOf, placeBox, sizeOf, sizes, faces, maxWidgets, sanitise, sanitiseList, anchors");
const F = load("../../services/StoredFile.js", {}, "open, kept, result, rest, beside, WRITABLE");
const H = load("../HubLayout.js", {}, "order, hidden, GROUPS, PARTS");
const O = load("../OverviewStyle.js", {}, "clean");
const P = load("../ScreenPrefs.js", { HubLayout: H, OverviewStyle: O }, "clean, override, withValue, withoutOverride");
const S = load("SceneModel.js", { DesktopLayout: L, Stored: F, HubLayout: H, ScreenPrefs: P }, "capture, plan, stepOf, cleanStep, sideOf, settleCut, give, cleanHub, clean, parseLibrary, emptyLibrary, resolveRoles, rolesFor, exportText, importText, compare, newId, MAX_SCENES");
const plain = value => JSON.parse(JSON.stringify(value));
const none = { top: 0, bottom: 0, left: 0, right: 0 };

// The example of the plan: 1920×1080 at 1.25 with 66 px for the Hub.
const small = L.area(1536, 864, { ...none, bottom: 66 });
for (let i = 0; i < 10; i++) {
    const at = L.placeBox("top-right", 0, 0, 240, 108, small);
    assert.deepEqual(plain(at), { x: 1272, y: 24, w: 240, h: 108 });
    assert.deepEqual(plain(L.anchorOf(at, small)), { anchor: "top-right", dx: 0, dy: 0 });
}
// Another scale keeps the margin; a fraction of the screen would not.
const hung = L.sanitise({ id: "a", type: "clock", cx: 0.8, cy: 0.1, anchor: "bottom-right", dx: -10, dy: -20 });
for (const [w, h] of [[1920, 1080], [1536, 864], [2560, 1440], [1280, 720]]) {
    const r = L.rectFor(hung, w, h, { ...none, bottom: 66 });
    assert.deepEqual([w - r.x - r.w, h - r.y - r.h], [24 + 10, 24 + 66 + 20]);
}
assert.equal(L.sanitise({ type: "clock", anchor: "nowhere", dx: 1, dy: 1 }).anchor, undefined);

const hub = { order: ["core", "apps", "system"], hidden: [] };
const laptop = { name: "eDP-1", key: "BOE 1", width: 1920, height: 1080, reserved: { ...none, bottom: 66 }, hub };
const tv = { name: "HDMI-A-1", key: "LG 9", width: 2560, height: 1440, reserved: none, hub: { order: ["system", "apps", "core"], hidden: ["tray"] } };
const items = L.sanitiseList([
    { id: "clock1", type: "clock", screen: "eDP-1", cx: 0.1, cy: 0.1, size: "m", face: "dial" },
    { id: "note1", type: "note", screen: "eDP-1", cx: 0.5, cy: 0.5, text: "la clave es 1234" },
    { id: "cpu1", type: "cpu", screen: "HDMI-A-1", cx: 0.9, cy: 0.9, size: "l" }]);
const ctx = over => ({ outputs: [laptop, tv], items, known: {}, choice: null, available: () => true, ...over });
const work = S.capture("Trabajo", S.newId(), "tinta", [laptop, tv], items, {});
assert.deepEqual(plain(work.outputs.map(o => [o.role, o.widgets.map(w => w.ref)])), [["internal", ["clock1", "note1"]], ["external-1", ["cpu1"]]]);

// Nothing private in the file: no text, no monitor, no connector.
const file = S.exportText(work);
for (const secret of ["1234", "clave", "BOE", "LG 9", "eDP", "HDMI", "/home"])
    assert.ok(!file.includes(secret), secret);

// Applying what is already there changes nothing on screen, ten times over.
let list = items;
for (let i = 0; i < 10; i++) {
    const p = S.plan(work, ctx({ items: list }));
    assert.deepEqual(plain(p.changes), []);
    for (const item of p.items) {
        const o = item.screen === "eDP-1" ? laptop : tv;
        assert.deepEqual(plain(L.rectFor(item, o.width, o.height, o.reserved)), plain(L.rectFor(items.find(x => x.id === item.id), o.width, o.height, o.reserved)));
    }
    list = p.items;
}
assert.equal(list.find(item => item.id === "note1").text, "la clave es 1234", "a note keeps its text");

// Two layouts, there and back.
const moved = items.map(item => item.id === "clock1" ? L.sanitise({ ...item, cx: 0.9, cy: 0.9, size: "s" }) : item).concat([L.sanitise({ id: "extra", type: "memory", screen: "eDP-1", cx: 0.3, cy: 0.8 })]);
const play = S.capture("Trabajo", S.newId(), "", [laptop, tv], moved, {});
assert.notEqual(play.id, work.id, "the same name is another scene");
assert.notDeepEqual(plain(play.outputs), plain(work.outputs));
let there = S.plan(work, ctx({ items: moved }));
assert.deepEqual(plain(there.changes.map(c => [c.kind, c.id])), [["move", "clock1"], ["conceal", "extra"]]);
assert.equal(there.items.length, moved.length, "what is not in the scene is hidden, not removed");
let back = S.plan(play, ctx({ items: there.items }));
assert.deepEqual(plain(back.changes.map(c => c.kind)).sort(), ["move", "show"]);

// Undo gives back only what still holds the scene's value.
const prefs = (items, screens = {}, list = "") => ({ items, screens, list });
const undo = (now, before, after) => S.give(prefs(now), S.stepOf(work.id, "Trabajo", prefs(before), prefs(after), []), "before").items;
assert.deepEqual(plain(undo(there.items, moved, there.items)), plain(moved));
const touched = there.items.map(item => item.id === "clock1" ? { ...item, size: "l" } : item);
const undone = undo(touched, moved, there.items);
assert.equal(undone.find(item => item.id === "clock1").size, "l", "a later change by hand stays");
assert.equal(undone.find(item => item.id === "extra").hidden, undefined);

// A step: it goes to disk without what the notes say, there and back is the
// same desktop, and what the user wrote or moved since is the user's.
const noted = moved.map(item => item.id === "note1" ? L.sanitise({ ...item, cx: 0.2 }) : item).filter(item => item.id !== "cpu1");
const goes = S.plan(work, ctx({ items: noted }));
const screens = { "BOE 1": { label: "Panel", name: "eDP-1", overrides: { "bottomHub.hidden": "tray" } } };
const step = S.stepOf(work.id, "Trabajo", prefs(noted, screens), prefs(goes.items, screens, "folder:mar"),
    [{ key: "BOE 1", name: "eDP-1", label: "Panel", path: "bottomHub.hidden", before: "tray", after: "" }, { key: "LG 9", name: "HDMI-A-1", label: "LG", path: "bottomHub.order", after: "system,apps,core" }]);
const kept = plain(S.cleanStep(plain(step)));
assert.deepEqual(kept, plain(step), "it survives the file");
assert.ok(!/clave|1234/.test(JSON.stringify(step)));
const was = prefs(noted, screens), done = S.give(was, kept, "after");
assert.deepEqual([S.sideOf(was, kept), S.sideOf(done, kept)], ["before", "after"]);
assert.deepEqual(plain(done.items), plain(goes.items));
assert.deepEqual(plain(done.screens), { "BOE 1": { label: "Panel", name: "eDP-1", overrides: { "bottomHub.hidden": "" } }, "LG 9": { label: "LG", name: "HDMI-A-1", overrides: { "bottomHub.order": "system,apps,core" } } });
assert.deepEqual(plain(S.give(done, kept, "before")), plain(was), "and back, with a monitor that may be gone");
assert.deepEqual(plain(S.give(was, kept, "before")), plain(was), "twice is once");
const later = { ...done, list: "", items: done.items.map(item => item.id === "note1" ? { ...item, text: "otra cosa" } : item) };
assert.equal(S.sideOf(later, kept), "mixed");
const after = S.give(later, kept, "before");
assert.deepEqual([after.list, after.items.find(item => item.id === "note1").text, after.items.find(item => item.id === "note1").cx], ["", "otra cosa", 0.2]);
for (const bad of [null, {}, { ...plain(step), id: "x" }, { ...plain(step), widgets: [null] }, { ...plain(step), hub: [{ key: "a", path: "themeId", after: "x" }] }, { ...plain(step), list: 3 }])
    assert.equal(S.cleanStep(bad), null);

// The Hub is read the same from preferences (text) and from scenes (lists).
for (const [order, hidden] of [[["core", "apps", "system"], []], [["system", "core", "apps"], ["media", "tray"]], [["core", "core", "apps"], ["tray", "tray"]],
        [["core", "apps"], ["x"]], [["core", "apps", "system", "x"], ["mode", "status"]], [["core", "x", "system"], ["status"]], [[], ["status", "mode", "apps", "tray", "media"]]]) {
    const asText = [P.clean("bottomHub.order", order.join(",")), P.clean("bottomHub.hidden", hidden.join(","))];
    const asList = S.cleanHub({ order, hidden });
    assert.equal(asText[0] === undefined, asList === null, order.join());
    if (asList)
        assert.deepEqual([asList.order.join(","), asList.hidden.join(",")], asText);
    assert.ok(!(asText[1].includes("mode") && asText[1].includes("status")), "there is a way back to Settings");
}

// Without the second monitor its part is kept and its widgets are not touched.
const alone = S.plan(work, ctx({ outputs: [laptop], items: moved }));
assert.deepEqual(plain(alone.missing), ["external-1"]);
assert.deepEqual(plain(alone.items.find(item => item.id === "cpu1")), plain(items[2]));
// It comes back on another port: the same monitor, nothing twice.
const port = S.plan(work, ctx({ outputs: [laptop, { ...tv, name: "DP-2" }], known: { "external-1": "LG 9" }, items: alone.items }));
assert.equal(port.assign["external-1"], "DP-2");
assert.equal(port.items.filter(item => item.id === "cpu1").length, 1);
// Two equal monitors, or one this machine did not have there: ask.
const twin = [laptop, tv, { ...tv, name: "DP-2" }];
assert.deepEqual(plain(S.plan(work, ctx({ outputs: twin, known: { "external-1": "LG 9" } })).ask), ["external-1"]);
assert.deepEqual(plain(S.resolveRoles(["external-1"], [laptop, { ...tv, key: "Dell" }], { "external-1": "LG 9" }).ask), ["external-1"]);
assert.equal(S.plan(work, ctx({ outputs: twin, choice: { "external-1": "DP-2" } })).assign["external-1"], "DP-2");
assert.deepEqual(plain(S.resolveRoles(["internal"], [tv], {}).missing), ["internal"]);

// What cannot be placed is said, not forced.
const odd = plain(work);
odd.outputs[0].widgets.push({ ref: "future", type: "hologram", anchor: "top-left", offset: [0, 0], size: "m" });
const told = S.plan(S.clean(odd), ctx({ available: type => type !== "note" }));
assert.deepEqual(plain(told.omitted.map(o => [o.type, o.reason])), [["note", "unavailable"], ["hologram", "unknown"]]);
const tiny = { ...laptop, width: 420, height: 300, reserved: none };
const squeezed = S.plan(S.capture("x", S.newId(), "", [laptop], [L.sanitise({ id: "m", type: "monitors", screen: "eDP-1", size: "l" }), L.sanitise({ id: "d", type: "date", screen: "eDP-1" })], {}), ctx({ outputs: [tiny], items: [] }));
assert.deepEqual(plain(squeezed.changes.filter(c => c.kind === "shrink").map(c => c.type)), ["monitors", "date"]);
for (const box of Object.values(plain(squeezed.boxes)).flat())
    assert.ok(box.x >= 24 && box.y >= 24 && box.x + box.w <= 396 && box.y + box.h <= 276);
assert.ok(squeezed.conflicts.length > 0);
const nothing = S.plan(work, ctx({ outputs: [{ ...laptop, width: 200, height: 160, reserved: none }], items }));
assert.deepEqual(plain(nothing.omitted.map(o => o.reason)), ["no-room", "no-room"]);

// Exchange: a failure leaves the library alone and says why.
const library = { ...S.emptyLibrary(), scenes: [work] };
const imported = S.importText(file, library);
assert.equal(imported.error, "");
assert.notEqual(imported.scene.id, work.id, "an id already here is not written over");
assert.deepEqual(plain(imported.scene.outputs), plain(work.outputs));
assert.deepEqual([imported.dropped, imported.adjusted, imported.named], [0, false, true]);
const extra = plain(JSON.parse(file));
extra.outputs[0].widgets.push({ ref: "z", type: "clock" });
assert.deepEqual([S.importText(JSON.stringify(extra), library).dropped, S.importText(JSON.stringify({ ...JSON.parse(file), author: "x" }), library).adjusted], [1, true]);
const damaged = { "": "empty", "{": "json", "[]": "format", [file.replace('"schema": 1', '"schema": 9')]: "future", [file.replace('"outputs"', '"x"')]: "content", ["x".repeat(200000)]: "large" };
for (const [text, error] of Object.entries(damaged))
    assert.equal(S.importText(text, library).error, error);
assert.equal(S.importText(file, { scenes: Array(S.MAX_SCENES).fill(work) }).error, "full");
const sly = plain(work);
Object.assign(sly, { command: "rm -rf /", wallpaper: "/home/ana/x.png" });
sly.outputs[0].widgets[1].text = "secreto";
assert.ok(!/rm -rf|ana|secreto/.test(JSON.stringify(S.importText(JSON.stringify({ format: "cortetsu-scene", ...sly }), S.emptyLibrary()).scene)));

// The file on disk: only a whole reading may be written over.
const turned = plain(library);
turned.scenes[0].outputs[0].hub.hidden = ["tray", "apps"];
assert.equal(S.parseLibrary(JSON.stringify(turned)).state, "ok", "7.0 wrote the hidden parts in any order");
const disk = JSON.stringify(library);
const read = text => plain(S.parseLibrary(typeof text === "string" ? text : JSON.stringify(text)));
assert.deepEqual([read(disk).state, read(disk).library.scenes.length, read(disk).omitted], ["ok", 1, 0]);
for (const [text, state, reason] of [["", "empty", "empty"], ["  \n", "empty", "empty"], ["{", "broken", "json"], [disk.slice(0, 80), "broken", "json"],
        ["[]", "broken", "root"], ["null", "broken", "root"], ["{}", "broken", "schema"], ['{"schema":-1,"scenes":[]}', "broken", "schema"],
        ['{"schema":0,"scenes":[]}', "broken", "schema"], ['{"schema":1.5,"scenes":[]}', "broken", "schema"], ['{"schema":"2","scenes":[]}', "broken", "schema"],
        ['{"schema":1}', "broken", "list"], ['{"schema":1,"scenes":42}', "broken", "list"], ['{"schema":1,"scenes":[],"local":[]}', "broken", "local"],
        ['{"schema":1,"scenes":[],"local":{"roles":7}}', "broken", "local"], ['{"schema":2}', "future", "future"], ['{"schema":2,"scenes":42}', "future", "future"]])
    assert.deepEqual([read(text).state, read(text).reason, read(text).library.scenes.length], [state, reason, 0], text);
const second = plain(play);
const partial = read({ ...plain(library), scenes: [null, plain(work), 7, plain(work), { ...second, outputs: [...second.outputs, { role: "ceiling" }] }] });
assert.equal(partial.state, "partial");
assert.deepEqual(partial.notes, [{ at: 0, reason: "invalid" }, { at: 2, reason: "invalid" }, { at: 3, reason: "duplicate" }, { at: 4, reason: "adjusted" }]);
assert.deepEqual([partial.omitted, partial.adjusted, partial.library.scenes.length], [3, 1, 2]);
assert.ok(!JSON.stringify(partial.notes).includes("Trabajo"), "a reason names nothing of the user's");
const crowd = read({ ...plain(library), scenes: Array.from({ length: S.MAX_SCENES + 2 }, (_, i) => ({ ...plain(work), id: `scene-aaaa${i}` })) });
assert.deepEqual([crowd.state, crowd.omitted, crowd.library.scenes.length], ["partial", 2, S.MAX_SCENES]);
// A widget of another version is a widget, and what 7.0 left behind on
// removing a scene is not damage.
assert.equal(read({ ...plain(library), scenes: [odd] }).state, "ok");
const left = read({ ...plain(library), local: { roles: {}, projects: { "/p": "scene-gone1" }, lists: { "scene-gone1": "" }, applied: { id: "scene-gone1", missing: [] } } });
assert.deepEqual([left.state, left.library.local.projects], ["ok", {}]);
assert.equal(F.beside("/c/scenes.json", "original", new Date(2026, 0, 2, 3, 4, 5)), "/c/scenes.original-20260102-030405");
// The Hub never loses both ways back to Settings.
assert.deepEqual(plain(S.clean({ ...plain(work), outputs: [{ role: "internal", widgets: [], hub: { order: ["core", "apps", "system"], hidden: ["mode", "status"] } }] }).outputs[0].hub.hidden), ["mode"]);
assert.deepEqual(plain(S.compare(work, play).map(c => c.kind)), ["changed", "added"]);
assert.deepEqual(plain(S.compare(work, work)), []);
// A name cut at a space is read back as it was written, also by who wrote the space.
const longLabel = `${"a".repeat(59)} b`;
const cutScene = plain(S.clean({ ...plain(work), label: longLabel }));
assert.equal(cutScene.label, "a".repeat(59));
for (const label of [cutScene.label, longLabel.slice(0, 60)])
    assert.equal(S.parseLibrary(JSON.stringify({ schema: 1, scenes: [{ ...cutScene, label }] })).state, "ok", JSON.stringify(label));
// A change that was cut (7.2 F04): every state both files can be in. What is
// decided, once done, decides the same again and asks for no other writing.
const link = { before: { id: "scene-aaaa", missing: [] }, after: { id: "scene-bbbb", missing: ["external-1"] }, roles: {} };
for (const kind of ["apply", "undo"]) for (const side of ["before", "after", "mixed", "none"]) for (const linked of [true, false]) for (const applied of ["", "scene-aaaa", "scene-bbbb", "scene-cccc"]) {
    const step = { id: "scene-bbbb", ...(linked ? { link } : {}) };
    const say = JSON.stringify({ kind, side, linked, applied });
    const first = plain(S.settleCut(kind, step, side, applied));
    assert.equal(first.ask, side === "mixed" || linked && (kind === "apply" ? side === "before" && applied === "scene-bbbb" : side === "after" && applied === "scene-aaaa"), say);
    if (first.ask) { assert.equal(first.applied, null, say); continue; }
    const now = first.applied === null ? applied : first.applied.id;
    const again = plain(S.settleCut(kind, step, side, now));
    assert.deepEqual([again.ask, again.undo, again.applied === null ? now : again.applied.id], [false, first.undo, now], `${say}: twice`);
    // The way back is there exactly when the desktop has the scene.
    if (side !== "none") assert.equal(first.undo, side === "after", say);
    if (linked && applied === "scene-cccc") assert.equal(first.applied, null, `${say}: somebody else's stays`);
}
assert.deepEqual(plain(S.settleCut("apply", { id: "scene-bbbb", link }, "none", "scene-aaaa")), { ask: false, applied: link.after, undo: true }, "only the link was missing");
assert.deepEqual(plain(S.settleCut("apply", { id: "scene-bbbb" }, "none", "scene-aaaa")), { ask: false, applied: null, undo: false }, "7.1 did not say: nothing is guessed");
assert.equal(S.sideOf({ items: [], screens: {}, list: "" }, { id: "scene-bbbb", widgets: [], hub: [] }), "none");
const withLink = S.cleanStep({ id: "scene-bbbb", label: "B", widgets: [], hub: [], link: { ...link, roles: { internal: "P", ceiling: "x", "external-1": 7 }, more: 1 } });
assert.deepEqual(plain(withLink.link), { ...link, roles: { internal: "P" } });
assert.equal(S.cleanStep({ id: "scene-bbbb", label: "B", widgets: [], hub: [], link: { before: 7 } }).link, undefined);
// A monitor with no name of its own, as a virtual one: it was written as "" and
// that is not damage.
const nameless = S.parseLibrary(JSON.stringify({ schema: 1, scenes: [], local: { roles: { "external-1": "", internal: "P" } } }));
assert.equal(nameless.state, "ok");
assert.deepEqual(plain(nameless.library.local.roles), { internal: "P" });
console.log("OK: scene model");
