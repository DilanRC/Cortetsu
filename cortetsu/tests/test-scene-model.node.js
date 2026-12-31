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
const S = load("SceneModel.js", { DesktopLayout: L }, "capture, plan, undo, clean, parseLibrary, emptyLibrary, resolveRoles, rolesFor, exportText, importText, compare, newId, MAX_SCENES");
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
assert.deepEqual(plain(S.undo(there.items, moved, there.items)), plain(moved));
const touched = there.items.map(item => item.id === "clock1" ? { ...item, size: "l" } : item);
const undone = S.undo(touched, moved, there.items);
assert.equal(undone.find(item => item.id === "clock1").size, "l", "a later change by hand stays");
assert.equal(undone.find(item => item.id === "extra").hidden, undefined);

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
const damaged = { "": "empty", "{": "json", "[]": "format", [file.replace('"schema": 1', '"schema": 9')]: "future", [file.replace('"outputs"', '"x"')]: "content", ["x".repeat(200000)]: "large" };
for (const [text, error] of Object.entries(damaged))
    assert.equal(S.importText(text, library).error, error);
assert.equal(S.importText(file, { scenes: Array(S.MAX_SCENES).fill(work) }).error, "full");
const sly = plain(work);
Object.assign(sly, { command: "rm -rf /", wallpaper: "/home/ana/x.png" });
sly.outputs[0].widgets[1].text = "secreto";
assert.ok(!/rm -rf|ana|secreto/.test(JSON.stringify(S.importText(JSON.stringify({ format: "cortetsu-scene", ...sly }), S.emptyLibrary()).scene)));

// The file on disk: current, empty, cut short, from the future.
const disk = JSON.stringify(library);
assert.equal(S.parseLibrary(disk).library.scenes.length, 1);
assert.deepEqual([S.parseLibrary("").state, S.parseLibrary(disk.slice(0, 80)).state, S.parseLibrary('{"schema":2}').state], ["ok", "broken", "future"]);
// The Hub never loses both ways back to Settings.
assert.deepEqual(plain(S.clean({ ...plain(work), outputs: [{ role: "internal", widgets: [], hub: { order: ["core", "apps", "system"], hidden: ["mode", "status"] } }] }).outputs[0].hub.hidden), ["mode"]);
assert.deepEqual(plain(S.compare(work, play).map(c => c.kind)), ["changed", "added"]);
assert.deepEqual(plain(S.compare(work, work)), []);
console.log("OK: scene model");
