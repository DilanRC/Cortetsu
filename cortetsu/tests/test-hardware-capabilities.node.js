#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const load = (name, names) => {
    const context = {};
    vm.runInNewContext("String.prototype.arg = function (v) { return this.replace(/%\\d/, v); }; var qsTr = s => s;"
        + fs.readFileSync(`${__dirname}/../modules/hardware/${name}`, "utf8").replace(/^\.pragma.*$/m, "") + `\nglobalThis.__M__ = { ${names} };`, context);
    return context.__M__;
};
const C = load("Capabilities.js", "parse");
const read = C.parse(0, JSON.stringify({ time: 5, capabilities: [
    { id: "volumes", state: "stopped", unit: "udisks2.service", program: "udisksctl" },
    { id: "network", state: "denied", action: "org.x" }, { id: "battery", state: "unknown" },
    { id: "nvidia", state: "asleep" }, { id: "otra", state: "ready" }] }));
const by = Object.fromEntries(read.rows.map(row => [row.id, row]));
assert.equal(read.rows.length, 4, "what this version does not know is left out");
assert.match(by.volumes.step, /systemctl enable --now udisks2\.service/);
assert.match(by.network.step, /polkit no autoriza org\.x/);
assert.notEqual(by.volumes.step, by.network.step, "each one has its own next step");
assert.equal(by.battery.stateText, "Sin comprobar", "not asked is not absent");
assert.equal(by.nvidia.stateText, "En reposo");
assert.equal(C.parse(1, "").state, "error");
assert.equal(C.parse(0, "no").state, "error");

const V = load("Volumes.js", "message, partial, parseAction");
assert.match(V.message("eject", "replaced", "FOTOS", "", ""), /otra unidad en el lugar de FOTOS; no se hizo nada/);
assert.equal(V.parseAction(0, '{"outcome":"replaced"}').outcome, "replaced");
assert.match(V.partial([], "/dev/sdb2", device => `«${device}»`, "busy"), /sdb2/, "the busy one is named");
console.log("OK: hardware capabilities");
