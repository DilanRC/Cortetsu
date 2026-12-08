#!/usr/bin/env node
"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const source = fs.readFileSync(path.join(__dirname, "..", "services", "WeatherWallpaperRule.js"), "utf8");
assert.ok(source.startsWith(".pragma library\n"));
const context = {};
vm.createContext(context);
vm.runInContext(source.replace(/^\.pragma library\r?\n/, "") + "\nglobalThis.__E__ = { sky, folders, pick };", context);
const { sky, folders, pick } = context.__E__;

assert.strictEqual(sky(0), "despejado");
assert.strictEqual(sky(3), "nublado");
assert.strictEqual(sky(48), "niebla");
assert.strictEqual(sky(63), "lluvia");
assert.strictEqual(sky(81), "lluvia");
assert.strictEqual(sky(75), "nieve");
assert.strictEqual(sky(96), "tormenta");
assert.strictEqual(sky(undefined), "");
assert.deepStrictEqual(Array.from(folders(61, 0)), ["lluvia-noche", "lluvia"]);
assert.deepStrictEqual(Array.from(folders(61, 1)), ["lluvia"]);

const root = "/w";
const paths = ["/w/clima/lluvia/a.jpg", "/w/clima/lluvia/b.jpg", "/w/clima/lluvia/sub/c.jpg", "/w/otro.jpg", "/w/clima/lluviax/d.jpg"];
const first = () => 0;
assert.strictEqual(pick(paths, root, 61, 1, "", first), "/w/clima/lluvia/a.jpg");
assert.strictEqual(pick(paths, root, 61, 1, "/w/clima/lluvia/a.jpg", first), "/w/clima/lluvia/b.jpg", "never repeats when another exists");
assert.strictEqual(pick(["/w/clima/lluvia/a.jpg"], root, 61, 1, "/w/clima/lluvia/a.jpg", first), "/w/clima/lluvia/a.jpg");
assert.strictEqual(pick(paths, root, 61, 0, "", first), "/w/clima/lluvia/a.jpg", "night falls back to the day folder");
assert.strictEqual(pick(paths, root, 0, 1, "", first), "", "no folder means no change");
assert.strictEqual(pick(paths, root, 999, 1, "", first), "");
assert.strictEqual(pick(paths, "/w/", 61, 1, "", first), "/w/clima/lluvia/a.jpg", "a trailing slash in the root still matches");
for (const [code, name] of [[1,"despejado"],[2,"nublado"],[45,"niebla"],[51,"lluvia"],[67,"lluvia"],[71,"nieve"],[77,"nieve"],[80,"lluvia"],[82,"lluvia"],[85,"nieve"],[95,"tormenta"],[10,""],[null,""],["x",""]])
    assert.strictEqual(sky(code), name, `code ${code}`);
assert.deepStrictEqual(Array.from(folders(61, false)), ["lluvia-noche", "lluvia"]);
assert.deepStrictEqual(Array.from(folders(61, undefined)), ["lluvia"], "unknown counts as day");
const night = paths.concat(["/w/clima/lluvia-noche/n.jpg"]);
assert.strictEqual(pick(night, root, 61, 0, "", first), "/w/clima/lluvia-noche/n.jpg", "night folder first");
assert.strictEqual(pick(paths, root, 61, 1, "/w/otro.jpg", () => 0.999999), "/w/clima/lluvia/b.jpg", "current outside the folder");
console.log("test-weather-wallpaper.node: OK (sky buckets, night fallback, no repeats, no folder no change)");
