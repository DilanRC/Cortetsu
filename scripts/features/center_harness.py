"""The Integrations Center in a window of its own, with a helper that answers
from a table: no network, no account, no real program of the computer.

A scenario is a list of steps, each a line of JavaScript run in SHELL below
(`go("github")`, `key(Qt.Key_Escape)`, `click("planApply")`, `shot("repo")`,
`check(condition, "what")`). A table maps the words of an order to its answer.
"""
import copy
import json
import os
import re
import subprocess
import time
from pathlib import Path

from settings_harness import build_tree, run

HELPER = r'''#!/usr/bin/python3 -I
import json, os, sys, time
words = [word for word in sys.argv[1:] if word not in ("--json", "--early")]
with open(os.environ["CENTER_LOG"], "a") as log:
    log.write(json.dumps(words) + "\n")
table = json.load(open(os.environ["CENTER_TABLE"]))
token = None
if "--apply" in words:
    at = words.index("--apply")
    token = words[at + 1]
    words = words[:at] + words[at + 2:]
key = " ".join(words)
# The longest prefix wins, so a test names only the words it cares about.
found = max((k for k in table if key == k or key.startswith(k + " ")), key=len, default=None)
answer = table.get(found) if found else {"error": {"code": "failed", "message": "sin respuesta de prueba: " + key, "next": None}}
# One answer for each time it is asked, and the last one from then on.
if "turns" in answer:
    asked = sum(" ".join(json.loads(line)).startswith(found) for line in open(os.environ["CENTER_LOG"]))
    answer = answer["turns"][min(asked, len(answer["turns"])) - 1]
if "tiles" in answer:
    x0, y0, x1, y1 = map(int, words[3:7])
    answer = {"data": {"attribution": "", "tiles": [{"x": x, "y": y, "path": answer["tiles"]} for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)]}}
# What the last visit read, two hours ago.
if "early" in answer and "--early" in sys.argv:
    print(json.dumps({"schema": 1, "ok": True, "fetchedAt": int(time.time()) - 7200, "stale": False, "data": answer["early"], "error": None, "early": True}), flush=True)
if isinstance(answer, dict) and answer.get("sleep"):
    time.sleep(answer["sleep"])
# A write that takes its time: only one that was not cut short gets to say so.
if isinstance(answer, dict) and answer.get("lasts") and (token or "plan" not in answer):
    time.sleep(answer["lasts"])
    with open(os.environ["CENTER_LOG"], "a") as log:
        log.write(json.dumps(["finished", *words]) + "\n")
now = int(time.time())
if "error" in answer:
    print(json.dumps({"schema": 1, "ok": False, "fetchedAt": now, "stale": False, "data": answer.get("data"), "error": answer["error"]}))
    sys.exit(1)
if "plan" in answer:
    plan = dict(answer["plan"], token="t" * 64)
    plan.setdefault("undo", None)
    data = {"applied": True, "plan": plan, "result": answer.get("result", {})} if token else {"plan": plan}
    print(json.dumps({"schema": 1, "ok": True, "fetchedAt": now, "stale": False, "data": data, "error": None}))
else:
    stale = answer.get("stale", False)
    print(json.dumps({"schema": 1, "ok": True, "fetchedAt": now - (7200 if stale else 0), "stale": stale, "data": answer["data"],
                      "error": {"code": "offline", "message": "Sin conexión", "next": {"label": "Reintentar", "action": "retry"}} if stale else None}))
'''

SHELL = r'''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules"
import "modules/center" as Center
import "services"
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR") ?? ""
    readonly property string theme: Quickshell.env("THEME_ID") ?? "ink"
    readonly property var steps: JSON.parse(Quickshell.env("CENTER_STEPS"))
    // Evaluated once, here. Qt 6.12.0 compiles a handler that runs often, and an
    // `eval` in it leaves garbage where the collector looks: the shell crashes.
    readonly property var actions: eval(`[${steps.map(step => `() => { ${step} }`).join(",")}]`)
    readonly property var colours: CortetsuColours
    property int at: 0
    property bool busy: false
    property real until: 0
    readonly property var content: find(window.contentItem, "centerLoader")?.item ?? null
    readonly property var page: content?.page ?? null

    QtObject {
        id: cortetsuState
        property bool center: false
        function setRetained(flag, value) { center = value; return true; }
        function setFlag(flag, value) { return true; }
    }
    QtObject { id: state; property var cortetsuState: cortetsuState }
    Window {
        id: window
        visible: true
        width: Number(Quickshell.env("CENTER_WIDTH") || 1920)
        height: Number(Quickshell.env("CENTER_HEIGHT") || 1080)
        color: CortetsuDesign.colorSurface
        Center.Wrapper { anchors.fill: parent; screen: Quickshell.screens[0]; screenState: state }
    }
    TestEvent { id: events }

    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) {
            const found = find(child, name);
            if (found) return found;
        }
        return item.contentItem && item.contentItem !== item ? find(item.contentItem, name) : null;
    }
    // The one a hand can reach: a hidden view may have one with the same name.
    function shown(item, name) {
        if (!item || item.visible === false) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) {
            const found = shown(child, name);
            if (found) return found;
        }
        return null;
    }
    // Every visible text under an item, to check what the reader would see.
    function texts(item) {
        if (!item || item.visible === false) return [];
        const own = typeof item.text === "string" && item.text ? [item.text] : [];
        return [...(item.children ?? [])].reduce((all, child) => all.concat(texts(child)), own);
    }
    function sees(text) { return texts(window.contentItem).some(one => one.includes(text)); }
    // What the hands do is counted: a key or a chord, a click, a text.
    property int presses: 0
    // What a step leaves for a later one.
    property string first: ""
    property string second: ""
    function open() { presses++; cortetsuState.center = true; }
    function go(ref) { content.go(ref); }
    function key(code, modifiers) { presses++; events.keyClick(code, modifiers ?? Qt.NoModifier, -1); }
    function type(text) { presses++; for (const letter of text) events.keyClickChar(letter, Qt.NoModifier, -1); }
    function click(name) {
        const item = typeof name === "string" ? shown(window.contentItem, name) : name;
        if (!item) return fail(`nothing called ${name}`);
        presses++;
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1);
    }
    // The button called `label` in the row called `title`, as one points at it.
    function clickIn(title, label) {
        const all = (item, test) => !item || item.visible === false ? [] : (test(item) ? [item] : []).concat([...(item.children ?? [])].reduce((found, child) => found.concat(all(child, test)), []));
        const row = all(window.contentItem, item => item.title === title && item.clicked !== undefined)[0];
        const button = all(row, item => item.label === label || item.tooltipText === label)[0];
        if (button) click(button); else fail(`no ${label} in ${title}`);
    }
    function wait(ms) { until = Date.now() + ms; }
    function under(item, test) { return !item || item.visible === false || item.opacity === 0 ? [] : (test(item) ? [item] : []).concat([...(item.children ?? [])].reduce((found, child) => found.concat(under(child, test)), [])); }
    // What of an item is on screen, once cut by everything that clips it.
    function seen(item, x, y, width, height) {
        const at = item.mapToItem(window.contentItem, x, y);
        let [left, top, right, bottom] = [at.x, at.y, at.x + width, at.y + height];
        for (let box = item.parent; box; box = box.parent) {
            if (!box.clip) continue;
            const edge = box.mapToItem(window.contentItem, 0, 0);
            [left, top, right, bottom] = [Math.max(left, edge.x), Math.max(top, edge.y), Math.min(right, edge.x + box.width), Math.min(bottom, edge.y + box.height)];
        }
        return { left, top, right, bottom };
    }
    // Every text whole: not out of its own room, of its button, or over another.
    function fits(name) {
        const isText = item => typeof item.text === "string" && item.text !== "" && item.paintedWidth !== undefined && item.lineCount !== undefined;
        // Behind a dialog nothing is read; a tooltip and an icon are not text.
        const dialog = shown(window.contentItem, "planDialog");
        const all = under(dialog ?? content, isText).filter(item => item.iconSize === undefined).map(item => {
            const free = [item.width - item.paintedWidth, item.height - item.paintedHeight];
            const x = item.horizontalAlignment === Text.AlignHCenter ? free[0] / 2 : item.horizontalAlignment === Text.AlignRight ? free[0] : 0;
            const y = item.verticalAlignment === Text.AlignVCenter ? free[1] / 2 : item.verticalAlignment === Text.AlignBottom ? free[1] : 0;
            return { item, text: item.text.slice(0, 40), free, box: seen(item, x, y, item.paintedWidth, item.paintedHeight) };
        }).filter(one => one.box.right - one.box.left > 2 && one.box.bottom - one.box.top > 2);
        for (const { item, text, free } of all) {
            if (free[0] < -2 || free[1] < -2) fail(`${name}: «${text}» does not fit in ${Math.round(item.width)}x${Math.round(item.height)}, it takes ${Math.round(item.paintedWidth)}x${Math.round(item.paintedHeight)}`);
            for (let box = item.parent; box; box = box.parent) {
                if (box.clicked === undefined || box.height <= 0) continue;
                const at = item.mapToItem(box, 0, 0);
                if (at.y < -2 || at.y + item.height > box.height + 2 || at.x < -2 || at.x + item.width > box.width + 2) fail(`${name}: «${text}» leaves its button`);
                break;
            }
        }
        for (let i = 0; i < all.length; i++)
            for (let j = i + 1; j < all.length; j++) {
                const a = all[i].box, b = all[j].box;
                if (Math.min(a.right, b.right) - Math.max(a.left, b.left) > 3 && Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 4) fail(`${name}: «${all[i].text}» is over «${all[j].text}»`);
            }
    }
    // Tab goes through everything that takes the keyboard, always to something
    // one can see, and goes round: what the round leaves out is behind a trap.
    function reach(name) {
        const within = item => { for (let one = item; one; one = one.parent) if (one === content) return true; return false; };
        const label = item => `${String(item).split("(")[0]} «${item.Accessible?.name || item.label || item.title || item.placeholderText || item.objectName || ""}»`;
        const wanted = under(content, item => item.activeFocusOnTab === true && item.enabled && item.width > 0 && item.height > 0);
        const reached = [];
        let round = [];
        for (let i = 0; i < 400; i++) {
            events.keyClick(Qt.Key_Tab, Qt.NoModifier, -1);
            const now = window.activeFocusItem;
            if (!now || !within(now)) { fail(`${name}: Tab leaves the window after ${reached.length ? label(reached[reached.length - 1]) : "nothing"}`); return; }
            if (reached.includes(now)) { round = reached.slice(reached.indexOf(now)); break; }
            reached.push(now);
            const box = seen(now, 0, 0, now.width, now.height);
            if (box.right - box.left < 4 || box.bottom - box.top < 4) fail(`${name}: Tab goes to ${label(now)}, which is out of sight`);
        }
        const has = item => round.some(one => { for (let up = one; up; up = up.parent) if (up === item) return true; return false; });
        const lost = wanted.filter(item => !has(item));
        if (lost.length) fail(`${name}: Tab never gets to ${lost.map(label).slice(0, 6).join(", ")}`);
        console.log("CENTER_REACH", name, reached.length);
    }
    function shot(name) {
        fits(name);
        if (out) window.contentItem.grabToImage(result => result.saveToFile(`${out}/${name}-${theme}.png`));
        wait(250);
    }
    function check(condition, what) { if (!condition) fail(what); }
    function fail(what) { console.log("CENTER_FAIL", what, "| at", JSON.stringify(content?.place), "| sees", JSON.stringify(texts(window.contentItem)).slice(0, 1200)); }

    Timer {
        interval: 60; repeat: true; running: CortetsuConfig.loaded
        onTriggered: {
            if (root.busy || Date.now() < root.until) return;
            if (root.at >= root.steps.length) { console.log("CENTER_DONE", root.presses); Qt.quit(); return; }
            root.busy = true;
            const step = root.steps[root.at], act = root.actions[root.at++];
            console.log("CENTER_STEP", step);
            root.until = Date.now() + 140;
            try { act(); } catch (error) { root.fail(`${step}: ${error}`); }
            root.busy = false;
        }
    }
}
'''
# A library of three images that applies nothing.
WALLPAPERS = '''pragma Singleton
import QtQuick
import Quickshell
QtObject {
    property string wallsdir: Quickshell.env("CENTER_LIBRARY") ?? ""
    property var choice: ({ path: "", by: "", sky: "", at: 0 })
    property bool choiceLoaded: true
    readonly property string chosenBy: "person"
    function markSky(sky: string): void { choice = Object.assign({}, choice, { sky }); }
    function forgetChoice(): void {}
    property var list: wallsdir ? ["a", "faro", "montaña"].map(name => ({ path: `${wallsdir}/${name}.png`, name })) : []
    property string actualCurrent: ""
    property bool applying: false
    function reload() {}
    function apply(path) { return true; }
}
'''
ALL = ["INT-DEV-01", "INT-DEV-02", "INT-DEV-03", "INT-DEV-04", "INT-DEV-05", "INT-DEV-06", "INT-DEV-07", "INT-DISP-05",
       "INT-INFO-01", "INT-INFO-02", "INT-PERS-02", "INT-PERS-03", "INT-PERS-04", "INT-PROD-01", "INT-PROD-02"]
BAD = ("TypeError", "ReferenceError", "SyntaxError", "is not a type", "Binding loop", "Unable to assign", "Cannot read property",
       "is not installed", "Cannot open")


class Center:
    def __init__(self, folder: Path):
        self.folder = Path(folder)
        self.preferences = {}
        build_tree(self.folder)
        # Loaded by file: with its types named, as an installed generation is.
        for directory in {path.parent for path in self.folder.rglob("*.qml")}:
            (directory / "qmldir").write_text("".join(
                f"{'singleton ' if re.search('^pragma Singleton', path.read_text(encoding='utf-8'), re.M) else ''}{path.stem} 1.0 {path.name}\n"
                for path in sorted(directory.glob("*.qml")) if path.name[0].isupper()), encoding="utf-8")
        (self.folder / "modules/CortetsuWallpapers.qml").write_text(WALLPAPERS, encoding="utf-8")
        (self.folder / "main.qml").write_text(SHELL, encoding="utf-8")
        (self.folder / "center.qml").write_text(
            'import QtQuick\nimport Quickshell\nShellRoot { Loader { id: main; source: "file://" + Quickshell.shellPath("main.qml") }\n'
            '    Timer { interval: 100; running: main.status === Loader.Error; onTriggered: Qt.quit() } }\n', encoding="utf-8")

    def sized(self, text):
        """The same window with every text at that size."""
        other = copy.copy(self)
        other.preferences = {"textScale": dict.fromkeys(("secondary", "body", "title", "display"), text)}
        return other

    def play(self, label, steps, table, *, enabled=ALL, theme="ink", out=None, size=(1920, 1080), preferences=None, files=None, env=None, programs=None, tag=""):
        """Runs the steps; returns the orders the window gave to the helper."""
        label += tag
        room = self.folder / f"room-{label}-{theme}"
        room.mkdir()
        (room / "table.json").write_text(json.dumps(table), encoding="utf-8")
        (room / "log").touch()
        # Whatever the window opens is written down, never opened.
        (room / "bin").mkdir()
        for name in ("cortetsu-launch-persistent", "xdg-open", "gio", "gh", "vercel", "which", "pkexec"):
            double = room / "bin" / name
            double.write_text(f'#!/bin/sh\nprintf "%s\\n" "{name} $*" >> "{room}/opened"\n')
            double.chmod(0o755)
        for name, text in (programs or {}).items():
            (room / "bin" / name).write_text(text)
            (room / "bin" / name).chmod(0o755)
        (room / "opened").touch()
        try:
            output, _ = run(self.folder, "center.qml", "center", label=f"{label}-{theme}",
                            preferences={"schema": 1, "themeId": theme, "integrationsRevision": 3, "enabledIntegrations": list(enabled),
                                         "integrationAlerts": []} | self.preferences | (preferences or {}),
                            scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default", "variant": "tonal-spot",
                                    "origin": "theme", "colours": {}},
                            local_files={"cortetsu-center": HELPER, **(files or {})}, timeout=int(os.environ.get("CENTER_TIMEOUT", 45)),
                            env={"CENTER_STEPS": json.dumps(steps), "CENTER_TABLE": str(room / "table.json"), "CENTER_LOG": str(room / "log"),
                                 "CORTETSU_RENDER_DIR": str(out) if out else "", "THEME_ID": theme,
                                 "PATH": f"{room / 'bin'}:{self.folder / f'home-{label}-{theme}' / 'bin'}:/usr/bin:/bin",
                                 "CENTER_WIDTH": str(size[0]), "CENTER_HEIGHT": str(size[1])} | (env or {}))
        except subprocess.TimeoutExpired as error:
            said = error.output or b""
            said = said.decode(errors="replace") if isinstance(said, bytes) else said
            raise AssertionError(f"{label} ({theme}) no terminó:\n" + "\n".join(said.splitlines()[-12:])) from None
        lines = output.splitlines()
        wrong = [line for line in lines if "CENTER_FAIL" in line or any(mark in line for mark in BAD)]
        assert "CENTER_DONE" in output and not wrong, f"{label} ({theme}):\n" + "\n".join(wrong or lines[-40:])
        self.opened = (room / "opened").read_text().splitlines()
        self.presses = int(re.search(r"CENTER_DONE (\d+)", output)[1])
        return [json.loads(line) for line in (room / "log").read_text().splitlines()]
