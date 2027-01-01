#!/usr/bin/env node
"use strict";
// ProjectRecents.js: the launcher's ">proy" readers survive absent, corrupt
// and hostile files, and only ever produce local absolute paths.
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const source = fs.readFileSync(path.join(__dirname, "..", "modules", "launcher", "services", "ProjectRecents.js"), "utf8");
assert.ok(source.startsWith(".pragma library\n"));
const context = {};
vm.createContext(context);
vm.runInContext(source.replace(/^\.pragma library\r?\n/, "") + "\nglobalThis.P = { parseVscodeHistory, parseVscodeStorage, parseJetbrains, sources, splitTail, candidates, unique, existing, filter, executables, candidateNames, uriToPath, product, nameAmong, parsePlan };", context);
const P = context.P;
const same = (a, b, m) => assert.strictEqual(JSON.stringify(a), JSON.stringify(b), m || `${JSON.stringify(a)} != ${JSON.stringify(b)}`);

// VS Code history: folders and workspaces, local only, URI-decoded.
const history = JSON.stringify({ entries: [
    { folderUri: "file:///home/u/a%20b" },
    { workspace: { id: "x", configPath: "file:///home/u/w.code-workspace" } },
    { folderUri: "vscode-remote://ssh-remote%2Bhost/srv/app" },
    { fileUri: "file:///home/u/notes.txt" },
    { folderUri: "file://host/share" },
    { folderUri: "file:///home/u/x%0Ay" },
    { folderUri: "file:///home/u/%E0%A4%A" },
    null, 7, {}
] });
same(P.parseVscodeHistory(history), ["/home/u/a b", "/home/u/w.code-workspace"]);
// Absent, empty, corrupt or wrongly shaped sources are empty lists.
for (const bad of [undefined, null, "", "   ", "{", "[]", "null", "{\"entries\":3}", "<xml/>"]) {
    same(P.parseVscodeHistory(bad), [], `history ${bad}`);
    same(P.parseVscodeStorage(bad), [], `storage ${bad}`);
    same(P.parseJetbrains(bad, "/home/u"), [], `jetbrains ${bad}`);
}

// storage.json: legacy list, windows, backups.
same(P.parseVscodeStorage(JSON.stringify({
    openedPathsList: { entries: [{ folderUri: "file:///p/one" }, { workspace: { configPath: "file:///p/two.code-workspace" } }] },
    windowsState: { lastActiveWindow: { folder: "file:///p/three" }, openedWindows: [{ folder: "file:///p/four" }] },
    backupWorkspaces: { folders: [{ folderUri: "file:///p/five" }], workspaces: [], emptyWindows: [{ backupFolder: "1" }] }
})), ["/p/one", "/p/two.code-workspace", "/p/four", "/p/three", "/p/five"]);
// What this machine's storage.json really looks like: nothing to list.
same(P.parseVscodeStorage(JSON.stringify({ backupWorkspaces: { workspaces: [], folders: [], emptyWindows: [{ backupFolder: "x" }] }, windowsState: { lastActiveWindow: { backupPath: "/b" }, openedWindows: [] } })), []);

// JetBrains: $USER_HOME$, entities, newest activation first, legacy list.
const xml = `<application><component name="RecentProjectsManager"><option name="additionalInfo"><map>
<entry key="$USER_HOME$/old"><value><RecentProjectMetaInfo><option name="activationTimestamp" value="100" /></RecentProjectMetaInfo></value></entry>
<entry key="$USER_HOME$/new &amp; co"><value><RecentProjectMetaInfo><option name="activationTimestamp" value="900" /></RecentProjectMetaInfo></value></entry>
<entry key="relative/path"><value /></entry>
<entry key="/abs/none"><value /></entry>
</map></option>
<option name="recentPaths"><list><option value="$USER_HOME$/legacy" /></list></option></component></application>`;
same(P.parseJetbrains(xml, "/home/u"), ["/home/u/new & co", "/home/u/old", "/abs/none", "/home/u/legacy"]);
same(P.parseJetbrains("<entry key=\"$USER_HOME$/cut", "/home/u"), []);

// Sources found under ~/.config: only the known layouts, exact depth.
const found = [
    "/home/u/.config/Code/User/globalStorage/storage.json",
    "/home/u/.config/Code/User/globalStorage/state.vscdb",
    "/home/u/.config/Code/User/globalStorage/ext/storage.json",
    "/home/u/.config/Antigravity IDE/User/globalStorage/storage.json",
    "/home/u/.config/JetBrains/PhpStorm2026.2/options/recentProjects.xml",
    "/home/u/.config/JetBrains/Mystery2026.1/options/recentProjects.xml",
    "/home/u/.config/JetBrains/PhpStorm2026.2/options/other.xml",
    "/etc/Code/User/globalStorage/storage.json"
].join("\n");
const listed = P.sources(found, "/home/u/.config");
same(listed.map(s => [s.kind, s.ide]), [["vscode-db", "VS Code"], ["vscode-json", "VS Code"], ["jetbrains", "PhpStorm"]]);
same(P.sources("/x/cfg/Code/User/globalStorage/storage.json", "/x/cfg").length, 1, "XDG config dir");
same(P.sources("/home/u/.config/Code/User/globalStorage/storage.json", "/x/cfg").length, 0);
assert.strictEqual(P.product("DataGrip2026.2"), "DataGrip");
// VS Code 1.151 keeps its history in ~/.vscode-shared: read before the old one.
const moved = ["/home/u/.config/Code/User/globalStorage/state.vscdb", "/home/u/.vscode-shared/sharedStorage/state.vscdb", "/home/u/.vscode-shared/other/state.vscdb"].join("\n");
same(P.sources(moved, "/home/u/.config", "/home/u").map(s => [s.file, s.ide]), [["/home/u/.vscode-shared/sharedStorage/state.vscdb", "VS Code"], ["/home/u/.config/Code/User/globalStorage/state.vscdb", "VS Code"]]);

// tail -v output: a header-looking line inside a file is content, not a source.
const tail = "==> /a/one <==\nx\n==> /evil <==\ny\n\n==> /a/two <==\nz\n==> /a/one <==\nagain";
same(P.splitTail(tail, ["/a/one", "/a/two"]), { "/a/one": "x\n==> /evil <==\ny\n", "/a/two": "z\n==> /a/one <==\nagain" });
same(P.splitTail("", ["/a"]), {});

// Executables: only what `which` printed; an editor not installed is dropped.
const installed = P.executables("/usr/bin/code\n/home/u/.local/bin/datagrip\nnot-absolute\n");
same(installed, { code: "/usr/bin/code", datagrip: "/home/u/.local/bin/datagrip" });
assert.ok(P.candidateNames().includes("sqlite3") && P.candidateNames().includes("codium") && P.candidateNames().includes("webstorm"));
const vs = P.sources("/home/u/.config/Code - OSS/User/globalStorage/storage.json", "/home/u/.config")[0];
same(P.candidates(vs, ["/p/a"], installed), [], "Code - OSS never falls back to code");
same(P.candidates(vs, ["/p/a"], { "code-oss": "/usr/bin/code-oss" }).length, 1);
assert.strictEqual(P.candidates(vs, Array.from({ length: 90 }, (_, i) => `/p/${i}`), { "code-oss": "/x" }).length, 30, "per-source cap");
const cursor = P.sources("/home/u/.config/Cursor/User/globalStorage/storage.json", "/home/u/.config")[0];
same(P.candidates(cursor, ["/p/a"], installed), []);

// Duplicates collapse per editor, not across editors; existence filters.
const merged = P.unique([{ path: "/p/a", ide: "VS Code" }, { path: "/p/a", ide: "VS Code" }, { path: "/p/a", ide: "DataGrip" }, { path: "/p/gone", ide: "VS Code" }]);
assert.strictEqual(merged.length, 3);
same(P.existing(merged, "/p/a\n").map(i => i.ide), ["VS Code", "DataGrip"]);
same(P.existing(merged, ""), []);
const big = Array.from({ length: 900 }, (_, i) => ({ path: `/p/${i}`, ide: "x" }));
assert.strictEqual(P.unique(big).length, 400);

// Filter: every word, in name, path or editor, case-insensitive.
const list = [{ path: "/p/Cortetsu", ide: "VS Code" }, { path: "/p/web/site", ide: "WebStorm" }];
same(P.filter(list, "", 10).length, 2);
same(P.filter(list, "CORTE", 10).map(i => i.path), ["/p/Cortetsu"]);
same(P.filter(list, "web nothing", 10).length, 0);
same(P.filter(list, "site webstorm", 10).map(i => i.path), ["/p/web/site"]);
same(P.filter(list, "", 1).length, 1);

// Namesakes say the nearest folder that tells them apart, and nobody else does.
const shops = ["/w/ana/web/tienda", "/w/luis/web/tienda", "/w/blog", "/tienda"];
same(shops.map(path => P.nameAmong(path, shops)), ["tienda (ana)", "tienda (luis)", "blog", "tienda (/)"]);
same(P.nameAmong("/w/a/x", ["/w/a/x", "/w/b/x"]), "x (a)");

// An answer that is not a plan is not a plan with nothing missing.
for (const broken of ["", "{", "null", "[]", "{}", '{"parts":{}}', '{"parts":[null]}', '{"parts":[{"id":"editor"}]}', '{"parts":[{"id":"editor","state":"quizá"}]}'])
    assert.strictEqual(P.parsePlan(broken), null, broken);
same(P.parsePlan('{"parts":[],"workspace":null}'), { failed: "", parts: [], workspace: 0 });
same(P.parsePlan('{"parts":[{"id":"editor","state":"open"}],"workspace":3}').workspace, 3);

// Control rojo: a parser that kept remote URIs would fail here.
assert.strictEqual(P.uriToPath("vscode-remote://x/y"), "");
assert.strictEqual(P.uriToPath("file:///"), "");
console.log("PASS: project recents readers");
