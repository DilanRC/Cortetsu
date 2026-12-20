#!/usr/bin/env python3
"""The world clock card of the real Calendar surface works from the keyboard.

Content.qml, WorldClockCard, the WorldClock service and the real
`cortetsu-worldclock` helper run in Quickshell on the offscreen platform, with
HOME, state and config in a temporary tree and the machine zone forced to
America/Costa_Rica (no DST), so nothing touches the user's preferences or
session. Keys are real key events (QtTest TestEvent). The zones chosen must be
saved in preferences.json.

Needs a native runtime in dist/native (scripts/build-native.sh) because the
helper wrapper runs from it, and the system tz database. Set
CORTETSU_RENDER_DIR to keep PNGs of the card.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")

if not Path("/usr/share/zoneinfo/Asia/Kolkata").exists():
    print("SKIP: no tz database")
    sys.exit(0)

SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import Quickshell.Io
import "modules/calendar" as Calendar
import "modules/worldclock"
import "modules"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    property var kept: null
    property string timeBefore: ""
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("WORLDCARD_FAIL", reason); else checks++; }
    function find(item, test) {
        if (!item) return null;
        if (test(item)) return item;
        for (const child of item.children) { const hit = find(child, test); if (hit) return hit; }
        return null;
    }

    QtObject { id: retained; property bool calendar: true; function setRetained(name, value) { calendar = value; } }
    QtObject { id: screenState; property var cortetsuState: retained }

    Window {
        id: window
        width: 900; height: 660; visible: true; color: "#0B0D10"
        Calendar.Content { id: content; anchors.fill: parent; screenState: screenState }
    }
    TestEvent { id: events }

    function field(name) { return find(content, item => item.Accessible && item.Accessible.name === name && item.visible); }
    function button(name) { return find(content, item => item.Accessible && item.Accessible.role === Accessible.Button && item.Accessible.name === name && item.visible); }
    function text(value) { return find(content, item => item.text === value && item.visible); }
    function type(value) {
        for (const ch of value) {
            const code = ch.charCodeAt(0);
            const lower = code >= 97 && code <= 122;
            events.keyClick(lower ? code - 32 : code, Qt.NoModifier, -1);
        }
    }
    function snap(name) { if (renderDir) content.grabToImage(result => result.saveToFile(`${renderDir}/${name}.png`)); }
    function detailOf(zone) { return WorldClock.rows.find(r => r.zone === zone)?.detail ?? ""; }

    readonly property var steps: [
        () => CortetsuConfig.loaded && CortetsuConfig.defaults !== null,
        () => {
            verify(WorldClock.zones.length === 0, "no zones before the user picks any");
            verify(!content.showWorld && !content.showAlarms, "the Pomodoro is the default card");
            content.showAlarms = true;
            const open = button("Reloj mundial");
            verify(open !== null, "the alarms card offers the world clock");
            if (open) open.clicked();
            return true;
        },
        () => WorldClock.report !== null && WorldClock.localRow !== null,
        () => {
            verify(content.showWorld, "the button shows the world clock");
            verify(WorldClock.localRow.detail === "Costa Rica", `the local zone is named (${WorldClock.localRow.detail})`);
            verify(text("Busca una ciudad para añadir su hora") !== null, "an empty list says how to add");
            const search = field("Buscar zona horaria");
            verify(search !== null && field("Hora local a comparar") !== null, "both fields exist");
            search.forceActiveFocus();
            type("kolk");
            return true;
        },
        () => WorldClock.results.length === 1,
        () => {
            verify(WorldClock.results[0].zone === "Asia/Kolkata", "the search finds the city offline");
            verify(button("Añadir Kolkata") !== null, "a match has an Add button");
            snap("worldclock-search");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => WorldClock.zones.join() === "Asia/Kolkata",
        () => {
            verify(field("Buscar zona horaria").text === "", "adding clears the search");
            return WorldClock.rows.length === 1;
        },
        () => {
            verify(/\\+11 h 30$/.test(detailOf("Asia/Kolkata")), `Kolkata is +11 h 30 from Costa Rica (${detailOf("Asia/Kolkata")})`);
            // The Spanish name goes to the same zone; two more zones by Enter.
            const search = field("Buscar zona horaria");
            search.forceActiveFocus();
            type("londres");
            return true;
        },
        () => WorldClock.results.length > 0 && WorldClock.results[0].zone === "Europe/London",
        () => { events.keyClick(Qt.Key_Return, Qt.NoModifier, -1); return true; },
        () => WorldClock.zones.length === 2,
        () => {
            field("Buscar zona horaria").forceActiveFocus();
            type("chatham");
            return true;
        },
        () => WorldClock.results.length === 1,
        () => { events.keyClick(Qt.Key_Return, Qt.NoModifier, -1); return true; },
        () => WorldClock.zones.length === 3 && WorldClock.rows.length === 3,
        () => {
            // The minute tick must not rebuild the rows: focus and scroll stay.
            const del = button("Quitar Kolkata");
            verify(del !== null, "Kolkata's delete button exists");
            root.kept = del;
            root.timeBefore = WorldClock.rows.find(r => r.zone === "Asia/Kolkata").time;
            del.forceActiveFocus();
            verify(del.activeFocus, "the delete button takes the focus");
            WorldClock.nowEpoch += 60;
            return true;
        },
        () => {
            const del = button("Quitar Kolkata");
            const after = WorldClock.rows.find(r => r.zone === "Asia/Kolkata").time;
            verify(after !== root.timeBefore, `the minute moved the clock (${root.timeBefore} -> ${after})`);
            verify(del === root.kept, "the row is the same item after the tick");
            verify(del !== null && del.activeFocus, "the focus on the button survives the tick");
            return true;
        },
        () => {
            const chatham = detailOf("Pacific/Chatham");
            verify(/\\+(18|19) h 45$/.test(chatham), `Chatham is a quarter before the hour (${chatham})`);
            // Tab reaches each zone's delete button and the compare field.
            const deletes = [];
            let item = field("Buscar zona horaria");
            for (let i = 0; i < 40; ++i) {
                item = item.nextItemInFocusChain(true);
                if (item?.Accessible?.name?.startsWith("Quitar") ?? false) deletes.push(item.Accessible.name);
            }
            verify(deletes.length >= 3, `a delete button per zone is in the Tab order (${deletes.join()})`);
            verify(deletes.includes("Quitar Kolkata"), "the button names its zone");
            snap("worldclock-list");
            const compare = field("Hora local a comparar");
            compare.forceActiveFocus();
            type("25:00");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => WorldClock.error.length > 0,
        () => {
            verify(WorldClock.error.indexOf("HH:MM") >= 0, `a bad time is explained (${WorldClock.error})`);
            verify(!WorldClock.comparing, "nothing was compared");
            field("Hora local a comparar").clear();
            type("14:00");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => WorldClock.comparing && WorldClock.comparisonRows.length === 3,
        () => {
            const kolkata = WorldClock.comparisonRows.find(r => r.zone === "Asia/Kolkata");
            verify(WorldClock.comparisonLocal.time === "14:00", "the local row shows the chosen time");
            verify(kolkata.time === "01:30" && kolkata.detail === "Mañana · +11 h 30", `14:00 in Costa Rica is 01:30 tomorrow in Kolkata (${kolkata.time}, ${kolkata.detail})`);
            verify(text("14:00 aquí, allí") !== null, "the title says what is compared");
            snap("worldclock-compare");
            const back = button("Volver a la hora actual");
            verify(back !== null, "a button returns to the current time");
            back.clicked();
            return true;
        },
        () => !WorldClock.comparing,
        () => {
            verify(field("Hora local a comparar").text === "", "returning clears the field");
            const del = button("Quitar Kolkata");
            verify(del !== null, "Kolkata can be removed");
            del.clicked();
            return true;
        },
        () => WorldClock.zones.length === 2 && WorldClock.rows.length === 2,
        () => CortetsuConfig.saveState === "saved",
        () => {
            // Enter before the answer to what was typed arrives adds nothing.
            const search = field("Buscar zona horaria");
            search.forceActiveFocus();
            type("madr");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            verify(WorldClock.zones.length === 2, "Enter with no current answer adds nothing");
            return true;
        },
        () => WorldClock.resultsCurrent && WorldClock.results[0]?.zone === "Europe/Madrid",
        () => {
            // The text moves on: the answer for "madr" is now an old one.
            type("r");
            verify(!WorldClock.resultsCurrent, "an answer to an older query is not current");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            verify(WorldClock.zones.length === 2, "Enter does not add the result of an older query");
            field("Buscar zona horaria").clear();
            type("londres");
            return true;
        },
        () => WorldClock.resultsCurrent && WorldClock.results[0]?.zone === "Europe/London",
        () => {
            // Already there: a notice, no assignment, so no save.
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            verify(WorldClock.zones.length === 2, "a duplicate is not added");
            verify(WorldClock.notice === "Ya está en la lista", `the duplicate is explained (${WorldClock.notice})`);
            verify(CortetsuConfig.saveState === "saved", `a refused add does not save (${CortetsuConfig.saveState})`);
            verify(text("Ya está en la lista") !== null, "the notice is on the card");
            field("Buscar zona horaria").clear();
            verify(WorldClock.notice === "", "typing clears the notice");
            field("Hora local a comparar").forceActiveFocus();
            type("09:15");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => WorldClock.comparing,
        () => {
            button("Volver al Pomodoro").clicked();
            return true;
        },
        () => {
            verify(!content.showWorld && !content.showAlarms, "the back button returns to the Pomodoro");
            verify(WorldClock.consumers === 0, `no card on screen, no clock tick (${WorldClock.consumers})`);
            verify(!WorldClock.comparing && WorldClock.comparisonTime === "", "hiding the card drops the comparison");
            return true;
        }
    ]

    property int waitedMs: 0
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log("WORLDCARD_RUNTIME_PASS", root.checks); Qt.quit(); return; }
            root.busy = true;
            root.waitedMs += interval;
            try {
                if (root.steps[root.step]()) { root.step += 1; root.waitedMs = 0; }
                else if (root.waitedMs > 10000) { console.log("WORLDCARD_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) {
                console.log("WORLDCARD_FAIL", `step ${root.step}: ${error}`);
                Qt.quit();
            } finally {
                root.busy = false;
            }
        }
    }
}
"""

STUB = """#!/bin/sh
echo '{"status":"ok"}'
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-worldclock-card-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".local/bin").mkdir(parents=True)
    for helper in ("cortetsu-worldclock", "cortetsu-alarm"):
        (home / ".local/bin" / helper).symlink_to(ROOT / "bin" / helper)
    for helper in ("cortetsu-calendar", "cortetsu-pomodoro"):
        stub = home / ".local/bin" / helper
        stub.write_text(STUB)
        stub.chmod(0o755)
    (home / ".local/state/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu/calendar-events.json").write_text(json.dumps({"events": [], "calendars": []}))
    (home / ".config/cortetsu").mkdir(parents=True)
    runtime = home / "run"
    runtime.mkdir()
    runtime.chmod(0o700)
    env = {**os.environ, "LANG": "es_MX.UTF-8", "LC_TIME": "es_CR.UTF-8", "LC_ALL": "", "QT_QPA_PLATFORM": "offscreen",
           "TZ": "America/Costa_Rica", "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
           "XDG_RUNTIME_DIR": str(runtime), "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent",
           "CORTETSU_RENDER_DIR": RENDER_DIR}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=120)
    output = result.stdout + result.stderr
    assert "WORLDCARD_RUNTIME_PASS" in output, output
    for marker in ("WORLDCARD_FAIL", "TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, output
    saved = json.loads((home / ".config/cortetsu/preferences.json").read_text())
    assert saved["worldClockZones"] == ["Europe/London", "Pacific/Chatham"], saved.get("worldClockZones")

print("PASS: the world clock card searches, adds, compares and removes zones from the keyboard and saves them in the preferences")
