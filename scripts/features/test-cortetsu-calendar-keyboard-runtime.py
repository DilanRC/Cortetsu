#!/usr/bin/env python3
"""The real Calendar surface works from the keyboard.

Content.qml, CalendarService and CalendarModel run in Quickshell on the
offscreen platform with HOME, cache and config in a temporary tree and a
scripted `cortetsu-calendar` helper that only records its arguments. Keys are
real key events (QtTest TestEvent), so the check covers focus and event
propagation, not only the date arithmetic.

Before 2026-10-23 the surface had no key handling at all: a day could only be
chosen and a calendar only toggled with the pointer.

Set CORTETSU_RENDER_DIR to keep a PNG of the surface.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")

SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import Quickshell.Io
import "modules"
import "modules/calendar" as Calendar
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("CALENDAR_FAIL", reason); else checks++; }
    function day(date) { return Qt.formatDate(date, "yyyy-MM-dd"); }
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

    readonly property var steps: [
        () => Calendar.CalendarService.calendars.length === 2,
        () => {
            content.selectedDate = new Date(2026, 9, 31);
            content.forceActiveFocus();
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            verify(day(content.selectedDate) === "2026-11-01", `Right crosses into November (${day(content.selectedDate)})`);
            events.keyClick(Qt.Key_Up, Qt.NoModifier, -1);
            verify(day(content.selectedDate) === "2026-10-25", "Up goes back a week");
            events.keyClick(Qt.Key_PageDown, Qt.NoModifier, -1);
            verify(day(content.selectedDate) === "2026-11-25", "PageDown keeps the day");
            events.keyClick(Qt.Key_Left, Qt.ControlModifier, -1);
            verify(day(content.selectedDate) === "2026-11-25", "a chord is not a calendar move");
            events.keyClick(Qt.Key_Home, Qt.NoModifier, -1);
            verify(day(content.selectedDate) === day(new Date()), "Home returns to today");
            return true;
        },
        () => {
            // Tab from the surface reaches the calendar chips in order.
            const stops = [];
            let item = content;
            for (let i = 0; i < 30; ++i) {
                item = item.nextItemInFocusChain(true);
                if (item?.Accessible?.role === Accessible.CheckBox && !stops.includes(item)) stops.push(item);
            }
            const chips = stops;
            verify(chips.length === 2, `both calendars are in the Tab order (${chips.length})`);
            verify(chips[0].Accessible.name === "Personal" && chips[0].Accessible.checked, "the chip names its calendar and state");
            chips[1].forceActiveFocus();
            verify(chips[1].border.width > 0 && Qt.colorEqual(chips[1].border.color, CortetsuDesign.colorIndicator) && chips[0].border.width === 0, "the focused chip shows a ring");
            events.keyClick(Qt.Key_Space, Qt.NoModifier, -1);
            // Arrows on a chip still move the day: the surface owns them.
            content.selectedDate = new Date(2026, 9, 10);
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            verify(day(content.selectedDate) === "2026-10-11", "arrows work with a chip focused");
            // Qt.formatDate printed "Sunday, October 11" under a Spanish LANG.
            const title = find(content, item => item.objectName === "agendaTitle")?.text;
            verify(title === "Domingo, 11 de octubre", `the agenda date is Spanish (${title})`);
            return true;
        },
        () => {
            const log = calls.text();
            return log.includes("set-selection");
        },
        () => {
            verify(calls.text().includes("set-selection deportes true"), `Space toggles the focused calendar (${calls.text()})`);
            if (renderDir) content.grabToImage(result => result.saveToFile(`${renderDir}/calendar.png`));
            return true;
        },
        () => {
            // Today and the selected day must not look alike. `today` is pinned
            // so the check does not depend on the date the test runs.
            content.today = new Date(2026, 9, 23);
            content.selectedDate = new Date(2026, 9, 11);
            const today = find(content, item => item.objectName === "day-23");
            const selected = find(content, item => item.objectName === "day-11");
            verify(selected.border.width === 0 && today.border.width > 0, "today is a ring, the selected day a fill");
            return true;
        },
        () => {
            // A day without events centres its empty state in the agenda well.
            // Before 2.1 the column kept the width of its text and sat at the left.
            const empty = find(content, item => item.text === "No hay eventos" && item.visible);
            const title = find(content, item => item.objectName === "agendaTitle");
            if (!empty || !title || empty.width <= 0) return false;
            const centre = empty.mapToItem(title.parent, empty.width / 2, 0).x;
            const wellCentre = title.x + title.width / 2;
            verify(Math.abs(centre - wellCentre) <= 2, `the empty agenda is centred (${centre.toFixed(1)} vs ${wellCentre.toFixed(1)})`);
            // From here to the Integrations Center, on the same day.
            find(content, item => item.objectName === "calendarNext").clicked();
            verify(JSON.stringify(CortetsuShellState.centerWanted) === '{"section":"calendar","date":"2026-10-11"}', "an empty day leads to creating in it");
            content.selectedDate = new Date(2026, 9, 13);
            return true;
        },
        () => {
            const row = find(content, item => item.objectName === "agendaRow");
            if (!row) return false;
            row.forceActiveFocus();
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            verify(CortetsuShellState.centerWanted.view === "event" && CortetsuShellState.centerWanted.id === "e1", "Enter opens the event in the Center");
            const tasks = find(content, item => item.text === "Google Tasks" || item.label === "Google Tasks");
            tasks.clicked();
            verify(CortetsuShellState.centerWanted === "tasks", "Google Tasks opens its lists");
            return true;
        }
    ]

    FileView { id: calls; path: Quickshell.env("HOME") + "/calls.log"; watchChanges: true; onFileChanged: reload() }

    property int waitedMs: 0
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log("CALENDAR_RUNTIME_PASS", root.checks); Qt.quit(); return; }
            root.busy = true;
            root.waitedMs += interval;
            calls.reload();
            try {
                if (root.steps[root.step]()) { root.step += 1; root.waitedMs = 0; }
                else if (root.waitedMs > 10000) { console.log("CALENDAR_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) {
                console.log("CALENDAR_FAIL", `step ${root.step}: ${error}`);
                Qt.quit();
            } finally {
                root.busy = false;
            }
        }
    }
}
"""

HELPER = """#!/bin/sh
echo "$*" >> "$HOME/calls.log"
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-calendar-keys-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".local/bin").mkdir(parents=True)
    helper = home / ".local/bin/cortetsu-calendar"
    helper.write_text(HELPER)
    helper.chmod(0o755)
    (home / "calls.log").write_text("")
    (home / ".cache/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu/calendar-events.json").write_text(json.dumps({
        "events": [{"calendarId": "personal", "calendarName": "dilan", "calendarColor": "#4f8cff", "eventId": "e1", "title": "Parcial",
                    "start": "2026-10-13T09:00:00-06:00", "end": "2026-10-13T10:00:00-06:00", "allDay": False, "location": ""}],
        "calendars": [
            {"calendarId": "personal", "calendarName": "dilan", "primary": True, "calendarColor": "#4f8cff"},
            {"calendarId": "deportes", "calendarName": "Deportes", "primary": False, "calendarColor": "#36b37e"},
        ],
    }))
    (home / ".config/cortetsu").mkdir(parents=True)
    (home / ".config/cortetsu/preferences.json").write_text(
        '{"schema": 1, "enabledIntegrations": ["INT-PROD-01", "INT-PROD-02"], "integrationsRevision": 2}')
    (home / ".config/cortetsu/calendar-selection.json").write_text(json.dumps({"enabled": ["personal"]}))
    env = {**os.environ, "LANG": "es_MX.UTF-8", "LC_TIME": "es_CR.UTF-8", "LC_ALL": "", "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
           "CORTETSU_RENDER_DIR": RENDER_DIR}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    assert "CALENDAR_RUNTIME_PASS 16" in output, output
    for marker in ("CALENDAR_FAIL", "TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, output

print("PASS: the Calendar moves the day with arrows, PageUp/PageDown and Home, and its calendars toggle from the keyboard")
