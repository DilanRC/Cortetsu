#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const load = (file, names) => {
    const context = {};
    vm.runInNewContext(fs.readFileSync(`${__dirname}/../${file}`, "utf8").replace(/^\.pragma.*$/m, "") + `\nglobalThis.__M__ = { ${names} };`, context);
    return context.__M__;
};
const plain = value => JSON.parse(JSON.stringify(value));
const L = load("modules/wallpaper/WallpaperLists.js", "parse, withLabels, withExcluded, labelsOf, select, options, parseChoice");
const R = load("modules/wallpaper/WallpaperRotation.js", "pick");
const { decide } = load("services/WeatherWallpaperRule.js", "decide");

// Lists: a folder, a label, and what is left out of all of them.
const all = ["/w/a.png", "/w/clima/sol/x.png", "/w/noche/b.png", "/w/noche/c.png", "/w/nochebuena/d.png"];
let lists = L.parse("").lists;
assert.deepEqual(plain(L.select(all, "/w/", lists, "folder:noche")), ["/w/noche/b.png", "/w/noche/c.png"]);
lists = L.withLabels(lists, "/w/a.png", ["trabajo", " trabajo ", "", "calma"]);
lists = L.withLabels(lists, "/w/noche/b.png", ["calma"]);
assert.deepEqual(plain(L.labelsOf(lists, "/w/a.png")), ["calma", "trabajo"]);
assert.deepEqual(plain(L.select(all, "/w", lists, "label:calma")), ["/w/a.png", "/w/noche/b.png"]);
assert.deepEqual(plain(L.options(all, "/w", lists)), ["", "folder:noche", "folder:nochebuena", "label:calma", "label:trabajo"]);
lists = L.withExcluded(lists, "/w/noche/b.png", true);
assert.deepEqual(plain(L.select(all, "/w", lists, "label:calma")), ["/w/a.png"]);
assert.equal(L.select(all, "/w", lists, "").includes("/w/noche/b.png"), false, "left out of the whole folder too");
lists = L.withLabels(L.withExcluded(lists, "/w/noche/b.png", false), "/w/a.png", []);
assert.deepEqual(plain(lists.labels), { calma: ["/w/noche/b.png"] }, "a label nobody has disappears");
assert.deepEqual(plain(L.parse(JSON.stringify(lists)).lists), plain(lists));
assert.equal(L.select(all, "/w", lists, "label:otra").length, 0);
assert.equal(L.parse("{").state, "broken");
assert.equal(L.parse('{"schema":2}').state, "future");
assert.equal(L.parse('{"schema":1,"labels":{"__proto__":["/x"]},"excluded":[3,"rel","/y","/y"]}').lists.excluded.length, 1);

// A list is spent before anything repeats; an empty one shows nothing.
const list = L.select(all, "/w", L.parse("").lists, "folder:noche");
const first = R.pick(list, [], "/w/a.png", () => 0);
const second = R.pick(list, first.played, first.path, () => 0);
assert.deepEqual([first.path, second.path].sort(), plain(list));
assert.equal(R.pick([], [], "/w/a.png", () => 0), null);

// The weather and a person's choice.
const person = (sky, at) => ({ by: "person", sky, at });
assert.equal(decide({ by: "", sky: "", at: 0 }, "lluvia:1", 9000), "apply", "just turned on");
assert.equal(decide(person("", 0), "lluvia:1", 9000), "adopt", "chosen before any sky was known");
assert.equal(decide(person("sol:1", 8000), "lluvia:1", 9000), "adopt", "a late result does not take it away");
assert.equal(decide(person("lluvia:1", 8000), "lluvia:1", 99000), "none");
assert.equal(decide(person("sol:1", 1000), "lluvia:1", 9000), "apply", "another sky, hours later");
assert.equal(decide({ by: "weather", sky: "sol:1", at: 8999 }, "lluvia:1", 9000), "apply");
assert.equal(decide(person("sol:1", 1000), "", 9000), "none", "no sky, nothing to do");
assert.deepEqual(plain(L.parseChoice('{"path":"/a","by":"otro"}')), { path: "", by: "", sky: "", at: 0 });
console.log("OK: wallpaper lists and who chose it");
