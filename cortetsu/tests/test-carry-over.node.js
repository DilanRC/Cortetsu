"use strict";
// CarryOver.js: what comes back after an older generation wrote the file, and
// what it changed on purpose and stays.
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const source = fs.readFileSync(path.join(__dirname, "..", "modules", "CarryOver.js"), "utf8");
assert.ok(source.startsWith(".pragma library\n"));
const it = {};
vm.runInNewContext(source.replace(/^\.pragma library/, "") + ";globalThis.preferences = preferences; globalThis.contexts = contexts; globalThis.unusable = unusable;", it);
const same = (a, b, why) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b, why);

const known = { schema: 1, favouriteApps: [], screens: {}, wallpaperList: "" };
const kept = { schema: 1, favouriteApps: ["a", "b"], wallpaperList: "folder:x", old: 1,
    screens: { one: { label: "1", overrides: { "bottomHub.order": "core,system,apps", "bottomHub.spacing": "airy" } }, two: { label: "2", overrides: { "bottomHub.hidden": "tray" } }, three: { overrides: { "bottomHub.spacing": "airy" } } } };
const older = { schema: 1, favouriteApps: [], screens: { one: { label: "1", overrides: { "bottomHub.spacing": "compact" } } } };
same(it.preferences(older, kept, known), { schema: 1, favouriteApps: [], wallpaperList: "folder:x",
    screens: { one: { label: "1", overrides: { "bottomHub.spacing": "compact", "bottomHub.order": "core,system,apps" } }, two: { label: "2", overrides: { "bottomHub.hidden": "tray" } } } },
"what it did not know comes back; what it emptied or removed knowing it, does not");
const whole = Object.assign({}, older, { wallpaperList: "" });
assert.strictEqual(it.preferences(whole, kept, known), whole, "a list taken away on purpose stays away");
assert.strictEqual(it.preferences(older, null, known), older, "no copy, nothing invented");
// A copy is a file like any other: what is in it may be of any kind (A72-02).
for (const odd of [null, 7, "x", [], {}, { overrides: null }, { overrides: [] }, { overrides: { "bottomHub.order": 7 } }])
    same(it.preferences(older, { ...kept, screens: { odd, two: kept.screens.two } }, known).screens, { ...older.screens, two: kept.screens.two }, JSON.stringify(odd));
same(it.preferences(older, { ...kept, screens: null }, known).screens, older.screens, "no screens in the copy");
same(it.preferences({ ...older, screens: { one: null } }, kept, known).screens, { one: null, two: kept.screens.two }, "what is odd in the file itself is left for who reads it");
for (const odd of [null, 7, [], {}]) {
    const torn = { ...kept, wallpaperList: odd };
    assert.strictEqual(it.preferences(older, torn, known), older, `a list that is ${JSON.stringify(odd)}`);
    same(it.unusable(older, torn, known), ["wallpaperList"], "and it is said");
}
same(it.unusable(older, kept, known), []);
// A screen with something the older one did know is gone because it was taken away there.
same(it.preferences(older, { ...kept, screens: { four: { overrides: { "bottomHub.order": "apps,core,system", "bottomHub.spacing": "airy" } } } }, known).screens, older.screens, "a screen removed on purpose does not come back");

same(it.untouched(["a", "b"], { a: [1], b: false }, { a: [1], b: true, c: 1 }), ["a"], "what was chosen after the copy was offered is not filled in");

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
for (const odd of [{ custom: [null, 7] }, { applied: null, restore: 3 }, { applied: { dnd: true }, restore: { dnd: "no" } }, { custom: [{ id: "custom-1", scene: 9 }] }]) {
    const out = it.contexts({ version: 1, custom: [null, { id: "custom-1", name: "A" }], active: "", applied: {}, restore: {} }, { ...before, ...odd });
    same(out.custom[1].scene ?? "", odd.custom ? "" : "scene-aaaa", "only a scene is a scene");
    assert.ok(!out.leftover || Object.keys(out.leftover.applied).every(key => typeof out.leftover.applied[key] === typeof out.leftover.restore[key]));
}
console.log("PASS: after an older generation, what it did not know comes back and what it changed stays");
