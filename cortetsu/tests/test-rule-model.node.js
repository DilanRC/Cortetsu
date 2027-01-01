#!/usr/bin/env node
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const source = name => fs.readFileSync(`${__dirname}/../services/${name}`, "utf8").replace(/^\.(pragma|import).*$/gm, "");
const stored = {};
vm.runInNewContext(source("StoredFile.js") + "\nglobalThis.__S__ = { open, kept, result, rest };", stored);
const context = { Stored: stored.__S__ };
vm.runInNewContext(source("RuleModel.js")
    + "\nglobalThis.__M__ = { clean, parse, stringify, holds, triggered, step, simulate, cycle, examples, newId, MAX_CHAIN };", context);
const M = context.__M__;
const plain = value => JSON.parse(JSON.stringify(value));
const rule = (id, more) => ({ ...M.clean({ name: id, enabled: true, trigger: "power-disconnected", actions: [{ kind: "notice", value: "Conecta" }], ...more }, id) });
const facts = { onBattery: true, gameRunning: false, externalMonitor: false, context: "", minute: 23 * 60 };

// Unplugged and low: a repeated event does not repeat the notice.
const out = rule("rule-1", { minSeconds: 60 });
const low = rule("rule-2", { trigger: "battery-low", below: 20, actions: [{ kind: "powerProfile", value: "power-saver" }] });
const rules = [out, low];
let state = {};
const play = (event, at, more) => { const r = M.step(rules, event, { ...facts, ...more }, state, [], at, []); state = r.last; return plain(r); };
assert.deepEqual(play({ kind: "power-disconnected" }, 1000).run.map(a => a.kind), ["notice"]);
assert.deepEqual(play({ kind: "power-disconnected" }, 1300).notes.map(n => n.reason), ["too-soon"]);
assert.equal(play({ kind: "power-disconnected" }, 62000).run.length, 1);
// A clock put back does not silence it.
assert.equal(play({ kind: "power-disconnected" }, 62000 - 3600000).run.length, 1);
// Only crossing the level counts.
assert.equal(play({ kind: "battery-low", from: 21, to: 20 }, 1000).run.length, 1);
assert.deepEqual(play({ kind: "battery-low", from: 20, to: 19 }, 999999), { run: [], notes: [], last: plain(state) });
assert.equal(play({ kind: "battery-low", from: 21, to: -1 }, 9999999).run.length, 0, "unreadable is not empty");

// Conditions, exceptions, midnight, and what is not known.
assert.equal(M.holds({ kind: "time", value: "22:00-07:00" }, facts), true);
assert.equal(M.holds({ kind: "time", value: "22:00-07:00" }, { minute: 12 * 60 }), false);
assert.equal(M.holds({ kind: "gameRunning", value: true, not: true }, facts), true);
assert.equal(M.holds({ kind: "onBattery", value: true, not: true }, {}), null);
const asks = rule("rule-3", { conditions: [{ kind: "onBattery", value: true }] });
assert.deepEqual(plain(M.step([asks], { kind: "power-disconnected" }, {}, {}, [], 1, []).notes), [{ rule: "rule-3", reason: "unknown", detail: "onBattery" }]);

// The higher priority wins, and what the coordinator owns is left.
const quiet = rule("rule-4", { priority: 75, actions: [{ kind: "dnd", value: true }, { kind: "powerProfile", value: "balanced" }] });
const loud = rule("rule-5", { priority: 25, actions: [{ kind: "dnd", value: false }] });
const both = plain(M.step([loud, quiet], { kind: "power-disconnected" }, facts, {}, ["power"], 1, []));
assert.deepEqual(both.run, [{ rule: "rule-4", kind: "dnd", value: true }]);
assert.deepEqual(both.notes, [{ rule: "rule-4", reason: "owned", detail: "powerProfile" }, { rule: "rule-5", reason: "conflict", detail: "dnd" }]);

// C15: a rule that brings back its own event, alone or through another.
const self = rule("rule-6", { trigger: "context-changed", actions: [{ kind: "context", value: "focus" }] });
const enter = rule("rule-7", { actions: [{ kind: "context", value: "battery" }] });
const swap = rule("rule-8", { trigger: "context-changed", actions: [{ kind: "context", value: "normal" }] });
assert.equal(M.cycle(self, []), true);
assert.equal(M.cycle(enter, [self]), false, "it sets another off, not itself");
assert.equal(M.cycle(swap, [self]), true);
const lines = plain(M.simulate([self, swap], [{ at: 1, event: { kind: "context-changed" }, facts: { ...facts, context: "gaming" } }], []));
assert.ok(lines.length <= M.MAX_CHAIN * 2, `${lines.length} lines`);
assert.ok(lines.some(line => line.notes.some(note => note.reason === "own-cycle" || note.reason === "conflict")));

// What the trial says is what would run, burst and clock change included:
// the same events, one by one, with doubles that keep what they are told.
for (const list of [[out], [quiet, loud], [enter, rule("rule-9", { trigger: "context-changed", actions: [{ kind: "dnd", value: true }] })]]) {
    const examples = M.examples(list[0], facts, 5_000_000);
    const said = plain(M.simulate(list, examples, [])).flatMap(line => line.run);
    const done = [];
    let last = {}, now = { ...facts };
    const run = (event, at, base, chain) => {
        const result = M.step(list, event, base, last, [], at, chain);
        last = result.last;
        for (const action of result.run) {
            done.push(plain(action));
            if (action.kind === "context" && action.value !== base.context)
                run({ kind: "context-changed" }, at, { ...base, context: action.value }, [...chain, action.rule]);
        }
    };
    for (const entry of examples)
        run(entry.event, entry.at, plain(entry.facts), []);
    assert.deepEqual(done, said);
    assert.equal(said.length > 0, true);
}

// The file: an action from another version stays, off, and goes back whole.
const future = { id: "rule-1", name: "Mañana", enabled: true, trigger: "power-connected", actions: [{ kind: "teleport", value: 1 }], extra: 7 };
const parse = value => plain(M.parse(typeof value === "string" ? value : JSON.stringify(value)));
const saved = JSON.parse(M.stringify([out, low, asks, quiet]));
assert.deepEqual([parse(saved).state, parse(saved).rules.length, parse(saved).rules[0].enabled], ["ok", 4, true], "what is written reads back whole");
const read = parse({ schema: 1, rules: [future, low] });
assert.deepEqual([read.state, read.rules.length, read.rules[0].enabled, read.rules[0].unknown, read.rules[1].enabled], ["ok", 2, false, 1, true]);
assert.deepEqual(JSON.parse(M.stringify(read.rules)).rules[0], future);
// What is not whole is shown, off, and says how much is missing.
const half = parse({ schema: 1, rules: [low, null, { name: "" }, low, { ...low, id: "rule-7", below: 900 }, { ...low, id: undefined, name: "a mano" }] });
assert.equal(half.state, "partial");
assert.deepEqual(half.notes, [{ at: 1, reason: "invalid" }, { at: 2, reason: "invalid" }, { at: 3, reason: "duplicate" }, { at: 4, reason: "adjusted" }, { at: 5, reason: "adjusted" }]);
assert.ok(half.rules.every(r => !r.enabled), "nothing half read runs");
assert.equal(new Set(half.rules.map(r => r.id)).size, half.rules.length);
assert.equal(parse({ schema: 1, rules: Array.from({ length: 30 }, (_, i) => ({ ...low, id: `rule-${i + 1}` })) }).omitted, 6);
for (const [text, state, reason] of [["", "empty", "empty"], ["{", "broken", "json"], ["[]", "broken", "root"], ["{}", "broken", "schema"], ['{"rules":[]}', "broken", "schema"],
        ['{"schema":-1,"rules":[]}', "broken", "schema"], ['{"schema":"x","rules":[]}', "broken", "schema"], ['{"schema":1,"rules":42}', "broken", "list"],
        ['{"schema":9,"rules":[]}', "future", "future"], ['{"schema":2}', "future", "future"]])
    assert.deepEqual([parse(text).state, parse(text).reason, parse(text).rules.length], [state, reason, 0], text);
assert.equal(parse('{"schema":1,"rules":[null]}').state, "partial");
assert.equal(M.clean({ name: "x", enabled: true, trigger: "power-connected", actions: [{ kind: "notice", value: "" }] }, "rule-1").enabled, false);
assert.equal(M.clean({ name: "x", trigger: "power-connected", conditions: [{ kind: "time", value: "25:00-07:00" }] }, "rule-1").unknown, 1);
// A name cut at a space is read back as it was written, also by who wrote the space.
const long = `${"a".repeat(47)} b`;
const cutAt = rule("rule-1", { name: long });
assert.equal(cutAt.name, "a".repeat(47));
assert.equal(parse(M.stringify([cutAt])).state, "ok");
assert.equal(parse(M.stringify([{ ...cutAt, name: long.slice(0, 48) }])).state, "ok");
console.log("OK: rule model");
