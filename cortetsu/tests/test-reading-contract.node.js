#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const context = {};
vm.runInNewContext(fs.readFileSync(`${__dirname}/../services/Reading.js`, "utf8").replace(".pragma library", "")
    + "\nglobalThis.__exports = { QUALITIES, TERMINAL, reading, accept, expire, begin, step, ended, label, qualityLabel };", context);
const R = context.__exports;

const read = (instance, revision, value, quality = "live") => R.reading("wifi", instance, revision, "wlan0", 10, quality, value);
let kept = R.accept(null, read("b", 1, "casa"), "b");
assert.equal(kept.value, "casa");
assert.equal(R.accept(kept, read("a", 900, "vieja"), "b"), kept, "another instance is ignored whatever its revision");
assert.equal(R.accept(kept, read("b", 0, "anterior"), "b"), kept, "an older revision does not go back");
assert.equal(R.accept(kept, read("b", 2, "oficina"), "b").value, "oficina");
assert.equal(R.accept(kept, read("c", 1, "nueva"), "c").value, "nueva", "after a restart revisions start again");
assert.equal(R.expire(kept).quality, "stale");
assert.equal(R.expire(read("b", 3, null)).quality, "unavailable");
assert.equal(R.reading("x", 1, 1, "", 0, "live", undefined).value, null, "no value is null, never 0");
// Missing, denied and no data read differently.
assert.equal(new Set(["unavailable", "denied", "unknown", "error", "stale", "loading"].map(R.qualityLabel)).size, 6);

// Each trace counts how often a terminal result would be announced.
function run(events) {
    let operation = R.begin(7, "gamemode", true), announced = 0;
    for (const [id, event] of events) {
        const next = R.step(operation, id, event);
        if (next !== operation && R.ended(next)) announced++;
        operation = next;
    }
    return [operation.state, announced];
}
const same = (events, state, times) => assert.deepEqual(run(events), [state, times], JSON.stringify(events));
same([[7, "accepted"], [7, "applied"]], "applied", 1);
same([[7, "applied"], [7, "accepted"]], "applied", 1);
same([[7, "accepted"], [7, "accepted"], [7, "applied"], [7, "applied"]], "applied", 1);
same([[7, "applied"], [7, "cancelled"]], "applied", 1);
same([[7, "cancelled"], [7, "applied"]], "cancelled", 1);
same([[6, "failed"], [7, "accepted"]], "accepted", 0);
same([[7, "divergent"], [7, "failed"]], "divergent", 1);
same([[7, "nonsense"]], "sent", 0);
assert.ok(R.TERMINAL.every(state => R.label(state)));
console.log("OK: readings and operations");
