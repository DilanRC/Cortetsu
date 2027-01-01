#!/usr/bin/env node
"use strict";
// What each file a library may hold becomes: what is said of it, what is kept
// through two rounds of reading, editing and writing, and what never runs
// (library-corpus.json, 7.2 F02).
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const load = (name, extra, names) => {
    const context = { ...extra };
    vm.runInNewContext(fs.readFileSync(`${__dirname}/../${name}`, "utf8").replace(/^\.(pragma|import).*$/gm, "") + `\nglobalThis.__exports = { ${names} };`, context);
    return context.__exports;
};
const Stored = load("services/StoredFile.js", {}, "open, kept, result, rest, WRITABLE");
const HubLayout = load("modules/HubLayout.js", {}, "order, hidden");
const DesktopLayout = load("modules/desktop/DesktopLayout.js", {}, "validAnchor, validType, sizes, faces, maxWidgets");
const Scenes = load("modules/desktop/SceneModel.js", { Stored, HubLayout, DesktopLayout, ScreenPrefs: {} }, "parseLibrary, exportText, importText, emptyLibrary");
const Rules = load("services/RuleModel.js", { Stored }, "parse, stringify, step, newId, clean");
const corpus = JSON.parse(fs.readFileSync(`${__dirname}/library-corpus.json`, "utf8"));
const plain = value => JSON.parse(JSON.stringify(value));
const at = (data, path) => path.split(".").reduce((value, key) => value?.[key], data);
// "@rule" is the sample; { "@": "rule", ... } is the sample with changes.
const fill = value => {
    if (typeof value === "string" && value[0] === "@") return plain(corpus[value.slice(1)]);
    if (Array.isArray(value)) return value.map(fill);
    if (!value || typeof value !== "object") return value;
    const { "@": base, ...own } = value;
    const out = base ? plain(corpus[base]) : {};
    for (const key of Object.keys(own)) out[key] = fill(own[key]);
    return out;
};

const DOMAINS = {
    scenes: {
        parse: text => Scenes.parseLibrary(text),
        write: (read, n) => JSON.stringify({ ...read.library, scenes: [...read.library.scenes, { ...plain(corpus.scene), id: `scene-new${n}` }], local: { ...read.library.local, roles: { ...read.library.local.roles, "external-3": "K" } } }),
        ids: read => read.library.scenes.map(scene => scene.id)
    },
    rules: {
        parse: text => Rules.parse(text),
        write: (read, n) => Rules.stringify([...read.rules, Rules.clean({ ...corpus.rule, name: `Nueva ${n}` }, Rules.newId(read.rules))], read.rest),
        ids: read => read.rules.map(rule => rule.id)
    }
};
let count = 0;
for (const [domain, { parse, write, ids }] of Object.entries(DOMAINS)) {
    for (const entry of corpus[domain]) {
        const text = entry.text ?? JSON.stringify(fill(entry.data));
        const say = `${domain}: ${entry.name}`;
        const read = parse(text);
        const links = read.notes.filter(note => note.reason === "link").length;
        assert.deepEqual([read.state, read.reason, read.omitted - links, links, read.adjusted],
            [entry.state, entry.reason, entry.omitted ?? 0, entry.links ?? 0, entry.adjusted ?? 0], say);
        assert.equal(new Set(ids(read)).size, ids(read).length, `${say}: every id is one`);
        if (entry.ids) assert.deepEqual(plain(ids(read)), entry.ids, say);
        count++;
        if (domain === "rules") {
            // The id on screen is the one that is written, and nothing of a file in doubt runs.
            const back = JSON.parse(Rules.stringify(read.rules, read.rest)).rules.map(rule => rule.id);
            assert.deepEqual(back, plain(ids(read)), `${say}: the id shown and the one written`);
            const event = { kind: "power-connected" };
            const ran = Rules.step(read.rules, event, {}, {}, [], 1, []).run.map(action => action.rule);
            assert.deepEqual(plain(ran), plain(read.state === "ok" ? read.rules.filter(rule => !rule.raw).map(rule => rule.id) : []), `${say}: what runs`);
        }
        if (read.state === "partial" && domain === "rules") {
            // The recovered copy is whole: nobody has to repair it by hand.
            assert.equal(parse(Rules.stringify(read.rules, read.rest)).state, "ok", `${say}: its copy`);
        }
        if (read.state !== "ok") continue;
        let now = text;
        for (const round of [1, 2]) {
            now = write(parse(now), round);
            const again = parse(now);
            assert.equal(again.state, "ok", `${say}: round ${round}`);
            assert.equal(ids(again).length, ids(read).length + round);
            for (const path of entry.keeps ?? [])
                assert.deepEqual(at(JSON.parse(now), path), at(JSON.parse(text), path), `${say}: ${path} after ${round}`);
        }
    }
}
// What is only of this machine, known or not, stays here.
const secret = { schema: 1, scenes: [plain(corpus.scene)], owner: "ana", local: { roles: { internal: "SERIE-1" }, projects: { "/casa/ana": "scene-aaaa" }, token: "abc" } };
const library = Scenes.parseLibrary(JSON.stringify(secret)).library;
const out = Scenes.exportText({ ...library.scenes[0], owner: "ana", token: "abc" });
assert.ok(!/ana|abc|SERIE/.test(out), out);
const brought = Scenes.importText(JSON.stringify({ ...JSON.parse(out), local: secret.local, token: "abc" }), library);
assert.ok(brought.scene && !/ana|abc|SERIE/.test(JSON.stringify(brought.scene)) && brought.adjusted && brought.named && brought.scene.id !== "scene-aaaa");
console.log(`OK: library corpus (${count} files)`);
