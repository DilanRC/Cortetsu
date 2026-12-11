#!/usr/bin/env node
"use strict";

// FileChooserLogic.globToRegExp: the fnmatch globs portals send, "[...]"
// "[...]" classes included, with fnmatch's rules for "]", "!" and bad ranges.

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const source = fs.readFileSync(path.join(__dirname, "..", "modules", "filechooser", "FileChooserLogic.js"), "utf8");
const context = {};
vm.createContext(context);
vm.runInContext(source.replace(/^\.pragma library\r?\n/, "") + "\nglobalThis.__G__ = globToRegExp;", context);
const match = (glob, name) => context.__G__(glob).test(name);

for (const [glob, name, expected] of [
    ["*.[zZ][iI][pP]", "Map Bench Warp 0.1.2.zip", true],
    ["*.[zZ][iI][pP]", "a.ZIP", true],
    ["*.[zZ][iI][pP]", "a.zap", false],
    ["*.*", "a.txt", true],
    ["*.zip", "a.zip", true],
    ["file?.txt", "file1.txt", true],
    ["[!a]*", "b.txt", true],
    ["[!a]*", "a.txt", false],
    ["[a-c].txt", "b.txt", true],
    ["[a-c].txt", "d.txt", false],
    ["[]].txt", "].txt", true],
    ["a[b", "a[b", true],
    ["a.(1)+", "a.(1)+", true],
    ["a\\b", "a\\b", true],
    ["[!]x", "[!]x", true],
    ["[!]x", "ax", false],
    ["[!]]x", "ax", true],
    ["[!]]x", "]x", false],
    ["[z-a]", "b", false],
    ["[]", "[]", true],
]) assert.strictEqual(match(glob, name), expected, `${glob} vs ${name}`);
console.log("PASS: file chooser globs match fnmatch classes, negation, ranges and literals");
