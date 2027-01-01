#!/usr/bin/env node
"use strict";
// What folds behind «Más» and in which order (modules/HubLayout.js, 7.2 F07).
const assert = require("node:assert/strict");
const vm = require("node:vm");
const source = require("node:fs").readFileSync(`${__dirname}/../modules/HubLayout.js`, "utf8").replace(".pragma library", "");
const { folded } = vm.runInNewContext(`${source}\n;({ folded })`);

// The case of the plan: 540 usable on a side, where mode, status and «Más»
// alone asked for 584 and left -44.
const sizes = { mode: 270, status: 260, apps: 90, tray: 90, media: 120, more: 40, spaces: 150, controls: 130, day: 45 };
const at = (room, change) => folded(room, { ...sizes, ...change }, 8, 6);
assert.equal(540 - (270 + 8 + 40 + 6 + 260), -44);
assert.deepEqual([...at(540).parts], ["media", "tray", "apps", "spaces"]);
assert.equal(at(540).spare, 106);

// One pixel short folds, the exact size does not, and one more changes nothing.
const whole = 270 + 6 + 120 + 8 + 90 + 8 + 90 + 6 + 260;
assert.deepEqual([...at(whole - 1).parts], ["media"]);
assert.deepEqual([...at(whole).parts], []);
assert.equal(at(whole).spare, 0);
assert.deepEqual([...at(whole + 1).parts], []);

// From wide to nothing: never fewer things folded with less room, always in
// the same order, and the room is kept until the very least.
const order = ["media", "tray", "apps", "spaces", "controls", "day"];
const least = 270 - 150 + 8 + 40 + 6 + 260 - 130 - 45;
let before = 0;
for (let room = 1100; room >= 0; --room) {
    const now = at(room);
    assert.ok(now.parts.length >= before, `${room}: ${now.parts}`);
    before = now.parts.length;
    assert.deepEqual([...now.parts], order.slice(0, before));
    assert.equal(now.spare >= 0, room >= least, `${room}: ${now.spare}`);
}
// What is not there is never behind «Más».
assert.deepEqual([...at(540, { media: 0, apps: 0 }).parts], ["tray", "spaces"]);
assert.deepEqual([...at(80, { apps: 0, mode: 0, spaces: 0, status: 0, controls: 0, day: 0, media: 0 }).parts], ["tray"]);
console.log("OK: the Hub folds in order, at the exact pixel, and keeps the way to everything");
