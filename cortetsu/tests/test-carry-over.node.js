"use strict";
// CarryOver.js: what comes back after an older generation wrote the file, and
// what it changed on purpose and stays.
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const source = fs.readFileSync(path.join(__dirname, "..", "modules", "CarryOver.js"), "utf8");
assert.ok(source.startsWith(".pragma library\n"));
const it = {};
vm.runInNewContext(source.replace(/^\.pragma library/, "") + ";globalThis.preferences = preferences; globalThis.contexts = contexts;", it);
const same = (a, b, why) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b, why);

const known = ["schema", "favouriteApps", "screens", "wallpaperList"];
const kept = { schema: 1, favouriteApps: ["a", "b"], wallpaperList: "folder:x", old: 1,
    screens: { one: { label: "1", overrides: { "bottomHub.order": "core,system,apps", "bottomHub.spacing": "airy" } }, two: { label: "2", overrides: { "bottomHub.hidden": "tray" } }, three: { overrides: { "bottomHub.spacing": "airy" } } } };
const older = { schema: 1, favouriteApps: [], screens: { one: { label: "1", overrides: { "bottomHub.spacing": "compact" } } } };
same(it.preferences(older, kept, known), { schema: 1, favouriteApps: [], wallpaperList: "folder:x",
    screens: { one: { label: "1", overrides: { "bottomHub.spacing": "compact", "bottomHub.order": "core,system,apps" } }, two: { label: "2", overrides: { "bottomHub.hidden": "tray" } } } },
"what it did not know comes back; what it emptied or removed knowing it, does not");
const whole = Object.assign({}, older, { wallpaperList: "" });
assert.strictEqual(it.preferences(whole, kept, known), whole, "a list taken away on purpose stays away");
assert.strictEqual(it.preferences(older, null, known), older, "no copy, nothing invented");

const before = { version: 1, custom: [{ id: "custom-1", name: "A", scene: "scene-aaaa", output: "x" }, { id: "custom-2", name: "B", scene: "scene-bbbb", output: "" }],
    active: "presentation", applied: { dnd: true, notificationPrivate: true }, restore: { dnd: false, notificationPrivate: false }, wallpaperRevision: 4, scene: { id: "s" }, output: null };
let after = { version: 1, custom: [{ id: "custom-1", name: "A2" }], active: "presentation", applied: { dnd: true }, restore: { dnd: false }, wallpaperRevision: 4 };
let out = it.contexts(after, before);
same(out.custom, [{ id: "custom-1", name: "A2", scene: "scene-aaaa", output: "x" }], "its new name, its scene, and the one removed stays removed");
same([out.applied, out.restore, out.scene, out.leftover ?? null], [before.applied, before.restore, { id: "s" }, null], "the same activation knows again all it changed");
out = it.contexts(Object.assign({}, after, { active: "", applied: {}, restore: {}, wallpaperRevision: 5 }), before);
same(out.leftover, { id: "presentation", applied: before.applied, restore: before.restore }, "let go of without knowing: to be asked about");
same([out.active, out.scene ?? null], ["", null]);
out = it.contexts(Object.assign({}, after, { wallpaperRevision: 6 }), before);
same([out.applied, out.scene ?? null], [{ dnd: true }, null], "turned off and on again there: that is another activation");
after = Object.assign({}, after, { scene: null });
assert.strictEqual(it.contexts(after, before), after, "a file this version wrote is not touched");
console.log("PASS: after an older generation, what it did not know comes back and what it changed stays");
