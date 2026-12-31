#!/usr/bin/env node
"use strict";

const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const source = fs.readFileSync(new URL("../modules/BatteryPolicy.js", `file://${__filename}`), "utf8");
const monitor = fs.readFileSync(new URL("../modules/BatteryMonitor.qml", `file://${__filename}`), "utf8");
assert.match(monitor, /BatteryPolicy\.crossedLowWarning\(lastPercentage, percentage, CortetsuConfig\.batteryLowWarningPercent\)/);
assert.match(monitor, /BatteryPolicy\.criticalDue\(percentage, criticalNoticeSent\)/);
assert.doesNotMatch(monitor, /percentage <= 3/);
// The behaviour of the monitor itself is in cortetsu/BatteryMonitorFixture.qml.
const context = {};
vm.runInNewContext(source.replace(".pragma library", "")
    + "\nglobalThis.__exports = { crossedLowWarning, criticalDue, criticalNow, liveReading };", context);
const policy = context.__exports;

assert.equal(policy.crossedLowWarning(11, 10, 10), true);
assert.equal(policy.crossedLowWarning(100, 19, 20), true);
assert.equal(policy.crossedLowWarning(20, 20, 20), false);
assert.equal(policy.crossedLowWarning(19, 15, 20), false);
assert.equal(policy.crossedLowWarning(10, 8, 10), false);
assert.equal(policy.crossedLowWarning(80, 0, 0), true);
assert.equal(policy.crossedLowWarning(80, 0, -1), false);
assert.equal(policy.crossedLowWarning(Number.NaN, 10, 10), false);
assert.equal(policy.criticalDue(3, false), true);
assert.equal(policy.criticalDue(0, false), true);
assert.equal(policy.criticalDue(4, false), false);
assert.equal(policy.criticalDue(3, true), false);
assert.equal(policy.criticalDue(-1, false), false);
assert.equal(policy.criticalDue(Number.NaN, false), false);
const at = (percent, onBattery = true, available = true) => policy.criticalNow({ available, onBattery, percent });
assert.equal(at(3), true);
assert.equal(at(0), true);
assert.equal(at(5), false);
assert.equal(at(3, false), false);
assert.equal(at(3, true, false), false);
assert.equal(at(-1), false);
assert.equal(policy.criticalNow(null), false);
// Two busctl answers. A battery that is not there, a level out of range and
// an answer cut short are no reading, never 0%.
const device = (over = {}) => JSON.stringify({ type: "a{sv}", data: [Object.fromEntries(Object.entries({ Type: 2, IsPresent: true, Percentage: 3, ...over })
    .map(([key, data]) => [key, { data }]))] });
const live = (over, onBattery = "true") => JSON.parse(JSON.stringify(policy.liveReading(`${device(over)}\n{"type":"b","data":${onBattery}}\n`)));
const none = { available: false, onBattery: false, percent: -1 };
assert.deepEqual(live(), { available: true, onBattery: true, percent: 3 });
assert.deepEqual(live({}, "false"), { available: true, onBattery: false, percent: 3 });
assert.deepEqual(live({ IsPresent: false }), none);
assert.deepEqual(live({ Type: 5 }), none);
assert.deepEqual(live({ Percentage: -1 }), none);
assert.deepEqual(live({ Percentage: "3" }), none);
assert.deepEqual(live({}, "null"), none);
for (const text of ["", "x", device(), undefined])
    assert.deepEqual(JSON.parse(JSON.stringify(policy.liveReading(text))), none);
console.log("test-battery-policy.node: OK (threshold crossing and invalid inputs)");
