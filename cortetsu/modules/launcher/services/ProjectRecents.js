.pragma library

// Recent projects of the editors installed here (launcher mode ">proy"),
// read from files the editors keep themselves. Every function is pure: text
// in, plain data out. A missing or corrupt source is an empty list, never an
// error, and only absolute local paths survive.

var MAX_PATHS = 400;
var MAX_PER_SOURCE = 30;

// ~/.config directory name → label and the executables that open it, the
// first one found on PATH wins. `shared`: the directory of $HOME where VS Code
// 1.151 moved its history (sharedDataFolderName of its product.json).
var vscode = Object.freeze({
    "Code": { label: "VS Code", exes: ["code"], shared: ".vscode-shared" },
    "Code - Insiders": { label: "VS Code Insiders", exes: ["code-insiders"] },
    "Code - OSS": { label: "Code - OSS", exes: ["code-oss"] },
    "VSCodium": { label: "VSCodium", exes: ["codium", "vscodium"] },
    "Cursor": { label: "Cursor", exes: ["cursor"] }
});

// JetBrains product (the directory name without its version) → label and exes.
var jetbrains = Object.freeze({
    "IntelliJIdea": { label: "IntelliJ IDEA", exes: ["idea", "intellij-idea-ultimate-edition"] },
    "IdeaIC": { label: "IntelliJ IDEA", exes: ["idea", "intellij-idea-community-edition"] },
    "PyCharm": { label: "PyCharm", exes: ["pycharm", "pycharm-professional"] },
    "PyCharmCE": { label: "PyCharm", exes: ["pycharm", "pycharm-community"] },
    "WebStorm": { label: "WebStorm", exes: ["webstorm"] },
    "PhpStorm": { label: "PhpStorm", exes: ["phpstorm"] },
    "CLion": { label: "CLion", exes: ["clion"] },
    "GoLand": { label: "GoLand", exes: ["goland"] },
    "RustRover": { label: "RustRover", exes: ["rustrover"] },
    "Rider": { label: "Rider", exes: ["rider"] },
    "RubyMine": { label: "RubyMine", exes: ["rubymine"] },
    "DataGrip": { label: "DataGrip", exes: ["datagrip"] },
    "DataSpell": { label: "DataSpell", exes: ["dataspell"] },
    "Aqua": { label: "Aqua", exes: ["aqua"] }
});

var DB_QUERY = "select value from ItemTable where key='history.recentlyOpenedPathsList'";

// "PhpStorm2026.2" → "PhpStorm".
function product(directory) {
    var match = /^([A-Za-z]+)\d/.exec(directory);
    return match ? match[1] : directory;
}

// Every executable name worth asking PATH for (the DB reader included).
function candidateNames() {
    var names = ["sqlite3"];
    var tables = [vscode, jetbrains];
    for (var t = 0; t < tables.length; t++)
        for (var key in tables[t])
            tables[t][key].exes.forEach(function (exe) { if (names.indexOf(exe) < 0) names.push(exe); });
    return names;
}

// `which` output → { name: absolute path }.
function executables(text) {
    var found = {};
    String(text || "").split("\n").forEach(function (line) {
        var path = line.trim();
        if (path.charAt(0) === "/" && path.indexOf("\0") < 0)
            found[path.slice(path.lastIndexOf("/") + 1)] = path;
    });
    return found;
}

// A local absolute path, or "" for anything else (remote URIs, relative
// paths, line breaks that would split a listing).
function cleanPath(path) {
    if (typeof path !== "string" || path.charAt(0) !== "/" || path.length < 2 || /[\n\r\0]/.test(path))
        return "";
    return path.length > 1 && path.charAt(path.length - 1) === "/" ? path.slice(0, -1) : path;
}

// "file:///home/me/a%20b" → "/home/me/a b". Only file:// with no host.
function uriToPath(uri) {
    if (typeof uri !== "string" || uri.indexOf("file://") !== 0)
        return "";
    try {
        return cleanPath(decodeURIComponent(uri.slice("file://".length)));
    } catch (e) {
        return "";
    }
}

function parseJson(text) {
    try {
        var value = JSON.parse(text);
        return value !== null && typeof value === "object" ? value : null;
    } catch (e) {
        return null;
    }
}

// Entries of VS Code's history.recentlyOpenedPathsList (the value stored in
// state.vscdb): folders and .code-workspace files, most recent first.
function parseVscodeHistory(text) {
    var data = parseJson(String(text || "").trim());
    var out = [];
    if (!data || !Array.isArray(data.entries))
        return out;
    data.entries.forEach(function (entry) {
        if (!entry || typeof entry !== "object")
            return;
        var path = uriToPath(entry.folderUri) || uriToPath(entry.workspace && entry.workspace.configPath);
        if (path)
            out.push(path);
    });
    return out;
}

// storage.json of older VS Code builds, and what its current ones still
// keep there: the legacy recent list, the windows open now and the folders
// with a backup. Missing keys are fine.
function parseVscodeStorage(text) {
    var data = parseJson(String(text || ""));
    var out = [];
    if (!data)
        return out;
    var add = function (uri) { var path = uriToPath(uri); if (path) out.push(path); };
    var listed = data.openedPathsList && data.openedPathsList.entries;
    (Array.isArray(listed) ? listed : []).forEach(function (entry) {
        if (entry) { add(entry.folderUri); add(entry.workspace && entry.workspace.configPath); }
    });
    var windows = data.windowsState || {};
    var opened = (Array.isArray(windows.openedWindows) ? windows.openedWindows : []).concat(windows.lastActiveWindow ? [windows.lastActiveWindow] : []);
    opened.forEach(function (win) {
        if (win) { add(win.folder); add(win.workspace && win.workspace.configPath); }
    });
    var backups = data.backupWorkspaces && Array.isArray(data.backupWorkspaces.folders) ? data.backupWorkspaces.folders : [];
    backups.forEach(function (entry) { if (entry) add(entry.folderUri); });
    return out;
}

// recentProjects.xml → project paths, most recently activated first. Reads
// both layouts: the per-project <entry key="…"> with an activation time and
// the older <option name="recentPaths"> list.
function parseJetbrains(text, home) {
    var source = String(text || "");
    var expand = function (raw) {
        var path = raw.replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
        return cleanPath(path.replace(/^\$USER_HOME\$/, home || ""));
    };
    var found = [];
    var entries = /<entry key="([^"]+)">([\s\S]*?)<\/entry>/g;
    var match;
    while ((match = entries.exec(source)) !== null) {
        var path = expand(match[1]);
        var stamp = /name="activationTimestamp"\s+value="(\d+)"/.exec(match[2]);
        if (path)
            found.push({ path: path, time: stamp ? Number(stamp[1]) : 0 });
    }
    var legacy = /<option name="recentPaths">([\s\S]*?)<\/list>/.exec(source);
    if (legacy) {
        var values = /<option value="([^"]+)"/g;
        var item;
        while ((item = values.exec(legacy[1])) !== null) {
            var legacyPath = expand(item[1]);
            if (legacyPath)
                found.push({ path: legacyPath, time: 0 });
        }
    }
    // Stable by source order for equal times.
    return found.map(function (entry, index) { return { entry: entry, index: index }; })
        .sort(function (a, b) { return b.entry.time - a.entry.time || a.index - b.index; })
        .map(function (wrapped) { return wrapped.entry.path; });
}

function sharedHistory(home, folder) {
    return home + "/" + folder + "/sharedStorage";
}

// `find` output over the config roots (XDG_CONFIG_HOME or ~/.config) → the sources worth reading:
// { file, kind: "vscode-json" | "vscode-db" | "jetbrains", ide: label, exes }.
function sources(text, configDir, home) {
    var config = (configDir || "") + "/";
    var out = [];
    String(text || "").split("\n").forEach(function (line) {
        for (var name in vscode)
            if (home && vscode[name].shared && line === sharedHistory(home, vscode[name].shared) + "/state.vscdb")
                out.push({ file: line, kind: "vscode-db", ide: vscode[name].label, exes: vscode[name].exes, shared: true });
        if (line.indexOf(config) !== 0)
            return;
        var parts = line.slice(config.length).split("/");
        var vs = parts.length === 4 && parts[1] === "User" && parts[2] === "globalStorage" && vscode.hasOwnProperty(parts[0]);
        if (vs && parts[3] === "storage.json")
            out.push({ file: line, kind: "vscode-json", ide: vscode[parts[0]].label, exes: vscode[parts[0]].exes });
        else if (vs && parts[3] === "state.vscdb")
            out.push({ file: line, kind: "vscode-db", ide: vscode[parts[0]].label, exes: vscode[parts[0]].exes });
        else if (parts.length === 4 && parts[0] === "JetBrains" && parts[2] === "options" && parts[3] === "recentProjects.xml") {
            // A product without a known launcher could never be opened.
            var known = jetbrains[product(parts[1])];
            if (known)
                out.push({ file: line, kind: "jetbrains", ide: known.label, exes: known.exes });
        }
    });
    // `find` lists in directory order: the editors' own history first (where
    // it is kept now before where an older build left it), then
    // their storage.json, then JetBrains, each by path, so the list is stable.
    var rank = { "vscode-db": 0, "vscode-json": 1, "jetbrains": 2 };
    out.sort(function (a, b) { return rank[a.kind] - rank[b.kind] || (b.shared ? 1 : 0) - (a.shared ? 1 : 0) || (a.file < b.file ? -1 : a.file > b.file ? 1 : 0); });
    return out.slice(0, 40);
}

// Output of `tail -v -n +1 -- files…` → { file: text }, keeping only the
// files that were asked for: a header-looking line inside a file cannot
// invent a source.
function splitTail(text, wanted) {
    var out = {};
    var current = null;
    String(text || "").split("\n").forEach(function (line) {
        var header = /^==> (.*) <==$/.exec(line);
        if (header && wanted.indexOf(header[1]) >= 0 && !out.hasOwnProperty(header[1])) {
            current = header[1];
            out[current] = [];
        } else if (current !== null) {
            out[current].push(line);
        }
    });
    for (var file in out)
        out[file] = out[file].join("\n");
    return out;
}

// Candidates { path, ide, exe } for a source's paths, first executable found
// on PATH; sources whose editor is not installed contribute nothing.
function candidates(source, paths, installed) {
    var exe = "";
    for (var i = 0; i < source.exes.length && !exe; i++)
        exe = installed[source.exes[i]] || "";
    if (!exe)
        return [];
    // Per source, so a long VS Code history cannot push JetBrains out.
    return paths.slice(0, MAX_PER_SOURCE).map(function (path) { return { path: path, ide: source.ide, exe: exe }; });
}

// One entry per (editor, path), in source order, capped for the argv of the
// existence check.
function unique(list) {
    var seen = {};
    var out = [];
    list.forEach(function (item) {
        var key = item.ide + "\0" + item.path;
        if (!seen[key] && out.length < MAX_PATHS) {
            seen[key] = true;
            out.push(item);
        }
    });
    return out;
}

// `find p1 p2 -maxdepth 0` prints the paths that exist.
function existing(list, text) {
    var present = {};
    String(text || "").split("\n").forEach(function (line) { if (line) present[line] = true; });
    return list.filter(function (item) { return present[item.path] === true; });
}

function baseName(path) {
    return path.slice(path.lastIndexOf("/") + 1);
}

function parentOf(path) {
    var cut = path.lastIndexOf("/");
    return cut > 0 ? path.slice(0, cut) : "/";
}

// The name, and only when another path of the list has the same one, the
// nearest folder that tells them apart.
function nameAmong(path, paths) {
    var name = baseName(path);
    var others = paths.filter(function (other) { return other !== path && baseName(other) === name; });
    if (others.length === 0)
        return name;
    var up = parentOf(path);
    others = others.map(parentOf);
    while (up !== "/" && others.some(function (other) { return baseName(other) === baseName(up); })) {
        up = parentOf(up);
        others = others.map(parentOf);
    }
    return name + " (" + (baseName(up) || "/") + ")";
}

// The answer of `cortetsu-project plan`, or null when it is not one.
function parsePlan(text) {
    var read = null;
    try {
        read = JSON.parse(text);
    } catch (e) {}
    if (!read || !Array.isArray(read.parts) || !read.parts.every(function (part) {
        return part && typeof part.id === "string" && ["open", "launch", "missing"].indexOf(part.state) >= 0;
    }))
        return null;
    return { failed: "", parts: read.parts, workspace: read.workspace > 0 ? read.workspace : 0 };
}

// Every word of the query must appear in the name or the path.
function filter(list, query, limit) {
    var words = String(query || "").toLowerCase().split(/\s+/).filter(function (w) { return w.length > 0; });
    var out = [];
    for (var i = 0; i < list.length && out.length < limit; i++) {
        var haystack = (baseName(list[i].path) + " " + list[i].path + " " + list[i].ide).toLowerCase();
        if (words.every(function (w) { return haystack.indexOf(w) >= 0; }))
            out.push(list[i]);
    }
    return out;
}
