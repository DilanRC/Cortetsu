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
    + "\nglobalThis.__exports = { crossedLowWarning, criticalDue };", context);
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
console.log("test-battery-policy.node: OK (threshold crossing and invalid inputs)");
