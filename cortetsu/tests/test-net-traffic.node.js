#!/usr/bin/env node
"use strict";
// Traces against services/NetTraffic.js: the rates and totals of NetworkUsage.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const source = fs.readFileSync(`${__dirname}/../services/NetTraffic.js`, "utf8");
const context = {};
vm.runInNewContext(source.replace(".pragma library", "")
    + "\nglobalThis.__exports = { empty, parse, sample, classify, names, topology, indices, stretches };", context);
const { empty, parse, sample, classify, names, topology, indices, stretches } = context.__exports;

const table = rows => "Inter-|\n face |\n" + Object.entries(rows)
    .map(([name, [rx, tx]]) => `  ${name}: ${rx} 1 0 0 0 0 0 0 ${tx} 1 0 0 0 0 0 0`).join("\n") + "\n";
const run = (state, seconds, rows) => sample(state, table(rows), seconds * 1000);
const kinds = JSON.stringify({ eth0: "physical", wlan0: "physical", tun0: "tunnel" });

// The trace of the plan (B10).
let s = classify(empty(), kinds);
s = run(s, 0, { eth0: [100, 0] });
assert.equal(s.downloadRate, null, "the first reading is only a baseline, not zero traffic");
s = run(s, 2, { eth0: [120, 0] });
assert.equal(s.downloadRate, 10);
s = run(s, 4, { eth0: [140, 0], tun0: [500000, 0] });
assert.equal(s.downloadRate, 10, "a new interface does not bring its whole counter");
s = run(s, 16, { eth0: [160, 0], tun0: [500020, 0] });
assert.equal(s.downloadRate, null, "12 s apart: new baseline");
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
assert.equal(s.attribution, "incomplete", "nobody says yet that it is the same one");
s = classify(s, kinds);
assert.equal(s.downloadRate, 20, "it comes back with a new baseline");

// A clock that does not advance gives no rate.
const still = run(s, 10, { eth0: [900000, 0], wlan0: [900160, 900000] });
assert.equal(still.downloadRate, null);

// A failed or cut reading keeps the previous one.
assert.equal(sample(s, "", 12000), null);
assert.equal(sample(s, "Inter-|\n face |\n eth0: 1 2 3 4 5 6 7 8\n", 12000), null, "nine columns are not enough");
assert.deepEqual(Object.keys(parse(table({ "eth0:1": [1, 2] }))), ["eth0:1"], "an alias keeps its name");

// A VPN and its cable carry the same bytes: only the cable is added.
s = run(classify(empty(), kinds), 0, { eth0: [1000, 500], tun0: [900, 400], lo: [7, 7] });
assert.deepEqual([s.download, s.upload, s.attribution], [1000, 500, "complete"]);
assert.deepEqual([...names(s, "physical")], ["eth0"]);
assert.deepEqual([...names(s, "logical")], ["tun0"]);

// R1: with an interface of unknown kind there is no sum, only each one.
s = run(classify(empty(), JSON.stringify({ eth0: "physical" })), 0, { eth0: [1000, 0], odd0: [50, 0] });
assert.deepEqual([s.download, s.downloadRate, s.attribution], [null, null, "incomplete"]);
assert.deepEqual([s.interfaces.eth0.rx, s.interfaces.odd0.rx], [1000, 50]);
s = classify(s, JSON.stringify({ eth0: "physical", odd0: "bridge" }));
assert.deepEqual([s.download, s.attribution], [1000, "complete"], "classifying gives the total without a new reading");

// The trace of the plan with the tunnel unknown, both ways of the traffic.
s = classify(empty(), JSON.stringify({ eth0: "physical" }));
s = run(s, 0, { eth0: [100, 200] });
s = run(s, 2, { eth0: [120, 240] });
assert.deepEqual([s.downloadRate, s.uploadRate], [10, 20]);
s = run(s, 4, { eth0: [140, 280], tun0: [500000, 700000] });
s = run(s, 6, { eth0: [160, 320], tun0: [500100, 700200] });
assert.deepEqual([s.downloadRate, s.uploadRate], [null, null], "never 60: the tunnel goes through the cable");
assert.deepEqual([s.interfaces.eth0.rxRate, s.interfaces.eth0.txRate, s.interfaces.tun0.rxRate], [10, 20, 50]);
// Classified: 10 again, for this instant only. The doubtful one stays empty.
s = classify(s, kinds, topology(s));
assert.deepEqual([s.downloadRate, s.uploadRate], [10, 20]);
assert.deepEqual([...s.downloads], [null, 10, null, 10]);
assert.deepEqual([...s.uploads], [null, 20, null, 20]);
assert.deepEqual(JSON.parse(JSON.stringify(stretches(s.downloads))), [[{ at: 1, value: 10 }], [{ at: 3, value: 10 }]], "no line across it");
const quiet = run(s, 8, { eth0: [160, 320], tun0: [500100, 700200] });
assert.equal(quiet.downloadRate, 0, "no traffic is zero, not missing");

// N5: an answer about another set of interfaces, or that is not one, is dropped.
const asked = topology(s);
const later = run(s, 8, { eth0: [180, 360], tun0: [500200, 700300], usb0: [9, 9] });
assert.equal(classify(later, kinds, asked), null);
for (const bad of ["", "{", "[]", "null", "7"])
    assert.equal(classify(s, bad), null, bad);

// The same name with a bigger counter and another index is another interface.
const ids = indices("Idx\tDevice    : Count Querier\tGroup\n1\tlo        :     2      V3\n\t\t\t\tFB0000E0     1 0:00000000\t\t0\n4\tusb0      :     1      V3\n5\tbr-61041581c457:     3      V3\n");
assert.deepEqual({ ...ids }, { lo: 1, usb0: 4, "br-61041581c457": 5 });
s = sample(classify(empty(), JSON.stringify({ usb0: "physical" })), table({ usb0: [100, 0] }), 0, { usb0: 4 });
s = sample(s, table({ usb0: [120, 0] }), 2000, { usb0: 4 });
assert.equal(s.downloadRate, 10);
s = sample(s, table({ usb0: [900000, 0] }), 4000, { usb0: 7 });
assert.equal(s.interfaces.usb0.rxRate, null, "its counter is not this one's traffic");
assert.equal(s.attribution, "incomplete", "nor its kind");
assert.notEqual(topology(s), "usb0#4");
// An index that cannot be read says nothing.
assert.equal(sample(s, table({ usb0: [900020, 0] }), 6000, {}).interfaces.usb0.rxRate, 10);

// The series has a bounded length.
for (let i = 0; i < 80; i++) s = run(s, 10 + i * 2, { usb0: [900100 + i, 0] });
assert.equal(s.downloads.length, 30);

// Many interfaces: linear and small.
const many = {};
for (let i = 0; i < 400; i++) many["veth" + i] = [i, i];
const started = process.hrtime.bigint();
run(run(empty(), 0, many), 2, many);
assert.ok(Number(process.hrtime.bigint() - started) < 50e6, "400 interfaces in under 50 ms");
console.log("OK: traffic per interface");
