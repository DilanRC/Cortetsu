#!/usr/bin/env node
"use strict";
// Against modules/settings/StableSelection.js.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const source = require("node:fs").readFileSync(`${__dirname}/../modules/settings/StableSelection.js`, "utf8").replace(".pragma library", "");
const { settle } = vm.runInNewContext(`${source}\n;({ settle })`);
const is = (got, key, at) => assert.deepEqual({ ...got }, { key, at });
is(settle(["a", "b", "c"], "", 0), "a", 0);
is(settle(["c", "a", "b"], "b", 1), "b", 2);
is(settle(["a", "c"], "b", 1), "c", 1);
is(settle(["a", "b"], "c", 2), "b", 1);
is(settle([], "b", 1), "b", 1);
is(settle(["b"], "b", 1), "b", 0);
is(settle(["x"], "b", -1), "x", 0);
console.log("OK: a selection follows who was selected");
