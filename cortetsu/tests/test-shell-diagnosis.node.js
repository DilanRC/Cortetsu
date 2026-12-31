#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const context = { Qt: { locale: () => "es" } };
vm.runInNewContext("Number.prototype.toLocaleString = function (l, f, d) { return this.toFixed(d); };"
    + fs.readFileSync(`${__dirname}/../modules/hardware/ShellDiagnosis.js`, "utf8").replace(".pragma library", "")
    + "\nglobalThis.__exports = { rows, report };", context);
const D = context.__exports;
const reading = { shell_pss_kib: 380000, pss_kib: 400000, swap_kib: 0, unread: 0,
    processes: [{ name: "qs", count: 1, pss_kib: 380000 }, { name: "nmcli", count: 2, pss_kib: 9000 }],
    caches: [{ id: "qml", bytes: 5 * 1048576 }], caches_complete: true,
    pressure: { memory: { avg10: 0, avg60: 0 }, cpu: null, io: null }, last_problem: null };
const find = (rows, label) => rows.find(row => row.label === label)?.value;

let rows = D.rows(reading, [{ name: "GPU", consumers: 2 }, { name: "Red", consumers: 0 }], { count: 0 });
assert.equal(find(rows, "Shell y ayudantes"), "391 MiB");
assert.equal(find(rows, "nmcli × 2"), "9 MiB");
assert.equal(find(rows, "GPU"), "2 vistas");
assert.equal(find(rows, "Red"), undefined, "a service nobody reads is not listed");
assert.equal(find(rows, "Memoria"), "0.0 % en 10 s · 0.0 % en 1 min");
assert.equal(find(rows, "Procesador"), "", "no PSI is no value, never 0");
assert.match(D.report(rows), /Procesador: No disponible/);
rows = D.rows(reading, [{ name: "GPU", consumers: 0 }], null);
assert.equal(find(rows, "Ninguna"), "Nadie las mira");
// A count below zero is a fault and must be seen.
assert.equal(find(D.rows(reading, [{ name: "GPU", consumers: -1 }], null), "GPU"), "-1 vistas");
assert.deepEqual([...D.rows({ error: "gone" }, [], null)], []);
console.log("OK: shell diagnosis");
