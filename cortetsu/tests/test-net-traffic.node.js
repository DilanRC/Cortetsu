#!/usr/bin/env node
"use strict";
// Traces against services/NetTraffic.js: the rates and totals of NetworkUsage.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const source = fs.readFileSync(`${__dirname}/../services/NetTraffic.js`, "utf8");
const context = {};
vm.runInNewContext(source.replace(".pragma library", "")
    + "\nglobalThis.__exports = { empty, parse, sample, classify, names };", context);
const { empty, parse, sample, classify, names } = context.__exports;

const table = rows => "Inter-|\n face |\n" + Object.entries(rows)
    .map(([name, [rx, tx]]) => `  ${name}: ${rx} 1 0 0 0 0 0 0 ${tx} 1 0 0 0 0 0 0`).join("\n") + "\n";
const run = (state, seconds, rows) => sample(state, table(rows), seconds * 1000);
const kinds = JSON.stringify({ eth0: "physical", wlan0: "physical", tun0: "tunnel" });

// The trace of the plan (B10).
let s = classify(empty(), kinds);
s = run(s, 0, { eth0: [100, 0] });
assert.equal(s.downloadRate, 0, "the first reading is only a baseline");
s = run(s, 2, { eth0: [120, 0] });
assert.equal(s.downloadRate, 10);
s = run(s, 4, { eth0: [140, 0], tun0: [500000, 0] });
assert.equal(s.downloadRate, 10, "a new interface does not bring its whole counter");
s = run(s, 16, { eth0: [160, 0], tun0: [500020, 0] });
assert.equal(s.downloadRate, 0, "12 s apart: new baseline");
s = run(s, 18, { eth0: [180, 40], tun0: [500020, 0] });
assert.equal(s.downloadRate, 10);
assert.equal(s.uploadRate, 20, "upload follows the same rules");

// The same with a second physical interface that appears.
s = run(classify(empty(), kinds), 0, { eth0: [100, 0] });
s = run(s, 2, { eth0: [120, 0], wlan0: [900000, 900000] });
assert.deepEqual([s.downloadRate, s.uploadRate], [10, 0]);
s = run(s, 4, { eth0: [140, 0], wlan0: [900040, 900000] });
assert.equal(s.downloadRate, 30);

// A reset, going away and coming back: no spike and no negative rate.
s = run(s, 6, { eth0: [5, 0], wlan0: [900080, 900000] });
assert.equal(s.downloadRate, 20, "eth0 was reset, wlan0 goes on");
s = run(s, 8, { wlan0: [900120, 900000] });
assert.deepEqual(Object.keys(s.interfaces), ["wlan0"], "an interface that went away is dropped");
s = run(s, 10, { eth0: [800000, 0], wlan0: [900160, 900000] });
assert.equal(s.downloadRate, 20, "it comes back with a new baseline");

// A clock that does not advance gives no rate.
const still = run(s, 10, { eth0: [900000, 0], wlan0: [900160, 900000] });
assert.equal(still.downloadRate, 0);

// A failed or cut reading keeps the previous one.
assert.equal(sample(s, "", 12000), null);
assert.equal(sample(s, "Inter-|\n face |\n eth0: 1 2 3 4 5 6 7 8\n", 12000), null, "nine columns are not enough");
assert.deepEqual(Object.keys(parse(table({ "eth0:1": [1, 2] }))), ["eth0:1"], "an alias keeps its name");

// A VPN and its cable carry the same bytes: only the cable is added.
s = run(classify(empty(), kinds), 0, { eth0: [1000, 500], tun0: [900, 400], lo: [7, 7] });
assert.deepEqual([s.download, s.upload, s.complete], [1000, 500, true]);
assert.deepEqual([...names(s, true)], ["eth0"]);
assert.deepEqual([...names(s, false)], ["tun0"]);

// An interface of unknown kind is added, and the total admits it.
s = run(classify(empty(), JSON.stringify({ eth0: "physical" })), 0, { eth0: [1000, 0], odd0: [50, 0] });
assert.deepEqual([s.download, s.complete], [1050, false]);
s = classify(s, JSON.stringify({ eth0: "physical", odd0: "bridge" }));
assert.deepEqual([s.download, s.complete], [1000, true], "classifying corrects the total without a new reading");

// Many interfaces: linear and small.
const many = {};
for (let i = 0; i < 400; i++) many["veth" + i] = [i, i];
const started = process.hrtime.bigint();
run(run(empty(), 0, many), 2, many);
assert.ok(Number(process.hrtime.bigint() - started) < 50e6, "400 interfaces in under 50 ms");
console.log("OK: traffic per interface");
