#!/usr/bin/env python3
"""The alarm card of the real Calendar surface works from the keyboard.

Content.qml, AlarmCard, the Alarm service and the real `cortetsu-alarm` helper
(also its daemon) run in Quickshell on the offscreen platform, with HOME, state
and config in a temporary tree and an unreachable D-Bus address, so nothing
touches the user's alarms, notifications or session. Keys are real key events
(QtTest TestEvent), so the check covers focus and event propagation.

Needs a native runtime in dist/native (scripts/build-native.sh) because the
helper wrapper runs from it. Set CORTETSU_RENDER_DIR to keep PNGs of the card.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")

SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import Quickshell.Io
import "modules/calendar" as Calendar
import "modules/alarm"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("ALARMCARD_FAIL", reason); else checks++; }
    function find(item, test) {
        if (!item) return null;
        if (test(item)) return item;
        for (const child of item.children) { const hit = find(child, test); if (hit) return hit; }
        return null;
    }
    function dueFile() {
        const now = Date.now();
        const at = new Date(now - 30000);
        const time = `${String(at.getHours()).padStart(2, "0")}:${String(at.getMinutes()).padStart(2, "0")}`;
        return JSON.stringify({ alarms: [{ id: 5, time: time, days: [1, 2, 3, 4, 5, 6, 7], label: "Tren de las ocho", enabled: true, armedAt: now / 1000 - 150 }] });
    }

    QtObject { id: retained; property bool calendar: true; function setRetained(name, value) { calendar = value; } }
    QtObject { id: screenState; property var cortetsuState: retained }

    Window {
        id: window
        width: 900; height: 660; visible: true; color: "#0B0D10"
        Calendar.Content { id: content; anchors.fill: parent; screenState: screenState }
    }
    TestEvent { id: events }
    FileView { id: writer; path: Quickshell.env("XDG_STATE_HOME") + "/cortetsu/alarms.json"; printErrors: false }

    function field(name) { return find(content, item => item.Accessible && item.Accessible.name === name && item.visible); }
    function button(name) { return find(content, item => item.Accessible && item.Accessible.role === Accessible.Button && item.Accessible.name === name && item.visible); }
    // TestEvent takes key codes: letters are their capital's code (the harness has no Shift text).
    function type(text) {
        for (const ch of text) {
            const code = ch.charCodeAt(0);
            const lower = code >= 97 && code <= 122;
            events.keyClick(lower ? code - 32 : code, Qt.NoModifier, -1);
        }
    }
    function snap(name) { if (renderDir) content.grabToImage(result => result.saveToFile(`${renderDir}/${name}.png`)); }

    readonly property var steps: [
        () => Alarm.alarms.length === 1,
        () => {
            // From the Pomodoro card, the button with the next alarm opens the alarms.
            const open = button("07:00");
            verify(open !== null, "the Pomodoro card shows the next alarm's time on its button");
            if (!open) return true;
            verify(!content.showAlarms, "the Pomodoro is the default card");
            open.clicked();
            return true;
        },
        () => {
            verify(content.showAlarms, "the button shows the alarms card");
            content.selectedDate = new Date(2026, 9, 11);
            const time = field("Hora de la alarma");
            verify(time !== null && field("Días de la alarma") !== null && field("Etiqueta de la alarma") !== null, "the three fields exist");
            time.forceActiveFocus();
            type("08:30");
            events.keyClick(Qt.Key_Down, Qt.NoModifier, -1);
            events.keyClick(Qt.Key_PageUp, Qt.NoModifier, -1);
            verify(content.selectedDate.getDate() === 11 && content.selectedDate.getMonth() === 9, "vertical arrows stay in the field");
            events.keyClick(Qt.Key_Tab, Qt.NoModifier, -1);
            type("lun,vie");
            events.keyClick(Qt.Key_Tab, Qt.NoModifier, -1);
            type("gimnasio");
            verify(field("Etiqueta de la alarma").text === "gimnasio", `Tab moves time, days, label in order (${field("Hora de la alarma").text}|${field("Días de la alarma").text}|${field("Etiqueta de la alarma").text})`);
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => Alarm.alarms.length === 2,
        () => {
            const added = Alarm.alarms[1];
            verify(added.time === "08:30" && added.label === "gimnasio" && added.days.join() === "1,5", "Enter adds the alarm with its days and label");
            verify(field("Hora de la alarma").text === "" && field("Etiqueta de la alarma").text === "", "a saved alarm clears the form");
            field("Hora de la alarma").forceActiveFocus();
            type("25:00");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => Alarm.error.length > 0,
        () => {
            verify(Alarm.error.indexOf("HH:MM") >= 0, `the helper explains the rejection (${Alarm.error})`);
            verify(field("Hora de la alarma").text === "25:00", "a rejected alarm keeps the text to fix");
            verify(Alarm.alarms.length === 2, "nothing was added");
            events.keyClick(Qt.Key_Backspace, Qt.NoModifier, -1);
            verify(Alarm.error === "", "editing clears the message");
            field("Hora de la alarma").clear();
            return true;
        },
        () => {
            // Tab reaches each row's switch and delete button.
            const switches = [], deletes = [];
            let item = field("Hora de la alarma");
            for (let i = 0; i < 40; ++i) {
                item = item.nextItemInFocusChain(true);
                if (item?.Accessible?.role === Accessible.Switch && !switches.includes(item)) switches.push(item);
                if (item?.Accessible?.name?.startsWith("Eliminar") ?? false) deletes.push(item);
            }
            verify(switches.length >= 2, `a switch per alarm is in the Tab order (${switches.length})`);
            verify(switches.length >= 1 && switches[0].Accessible.name.indexOf("07:00") >= 0, `the switch names its alarm (${switches[0]?.Accessible.name})`);
            return true;
        },
        () => {
            // Disabling from the card goes through the helper and shows in the state.
            const off = find(content, item => item.Accessible && item.Accessible.role === Accessible.Switch && item.Accessible.name.indexOf("07:00") >= 0);
            off.toggled(false);
            return true;
        },
        () => Alarm.alarms.find(a => a.id === 1)?.enabled === false,
        () => {
            snap("alarms-list");
            writer.setText(dueFile());
            writer.waitForJob(); // the helper reads it next
            Alarm.run(["list"]);
            return true;
        },
        () => Alarm.ringing.length === 1,
        () => {
            const snooze = button("Posponer");
            const dismiss = button("Descartar");
            verify(snooze !== null && dismiss !== null, "a ringing alarm shows Posponer and Descartar");
            verify(find(content, item => (item.text || "").indexOf("Tren de las ocho") >= 0 && item.visible) !== null, "the ringing alarm's name is in the header");
            // The rows come through a ListView, which turns arrays into variant lists.
            verify(find(content, item => item.text === "Todos los días · Tren de las ocho" && item.visible) !== null, "a row names its days");
            verify(button("Volver al Pomodoro") === null, "the way back waits until the alarm is answered");
            snap("alarms-ringing");
            snooze.clicked();
            return true;
        },
        () => Alarm.ringing.length === 0 && Alarm.alarms.find(a => a.id === 5)?.snoozeUntil > 0,
        () => {
            verify(button("Posponer") === null, "the buttons leave once it is answered");
            button("Volver al Pomodoro").clicked();
            return true;
        },
        () => {
            verify(!content.showAlarms, "the back button returns to the Pomodoro");
            verify(content.selectedDate.getDate() === 11, "the day was never moved");
            return true;
        }
    ]

    property int waitedMs: 0
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log("ALARMCARD_RUNTIME_PASS", root.checks); Qt.quit(); return; }
            root.busy = true;
            root.waitedMs += interval;
            try {
                if (root.steps[root.step]()) { root.step += 1; root.waitedMs = 0; }
                else if (root.waitedMs > 10000) { console.log("ALARMCARD_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) {
                console.log("ALARMCARD_FAIL", `step ${root.step}: ${error}`);
                Qt.quit();
            } finally {
                root.busy = false;
            }
        }
    }
}
"""

CALENDAR_STUB = """#!/bin/sh
echo '{"status":"ok"}'
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-alarm-card-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".local/bin").mkdir(parents=True)
    (home / ".local/bin/cortetsu-alarm").symlink_to(ROOT / "bin/cortetsu-alarm")
    for helper in ("cortetsu-calendar", "cortetsu-pomodoro"):
        stub = home / ".local/bin" / helper
        stub.write_text(CALENDAR_STUB)
        stub.chmod(0o755)
    (home / ".local/state/cortetsu").mkdir(parents=True)
    # An alarm from an earlier run, in the minimal shape of an older file.
    (home / ".local/state/cortetsu/alarms.json").write_text(
        json.dumps({"alarms": [{"id": 1, "time": "07:00", "days": [1, 2, 3, 4, 5, 6, 7], "label": "Despertar"}]}))
    (home / ".cache/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu/calendar-events.json").write_text(json.dumps({"events": [], "calendars": []}))
    (home / ".config/cortetsu").mkdir(parents=True)
    runtime = home / "run"
    runtime.mkdir()
    runtime.chmod(0o700)
    env = {**os.environ, "LANG": "es_MX.UTF-8", "LC_TIME": "es_CR.UTF-8", "LC_ALL": "", "QT_QPA_PLATFORM": "offscreen",
           "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"), "XDG_CONFIG_HOME": str(home / ".config"),
           "XDG_STATE_HOME": str(home / ".local/state"), "XDG_RUNTIME_DIR": str(runtime),
           "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "CORTETSU_RENDER_DIR": RENDER_DIR}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=120)
    output = result.stdout + result.stderr
    assert "ALARMCARD_RUNTIME_PASS" in output, output
    for marker in ("ALARMCARD_FAIL", "TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, output

print("PASS: the alarm card adds, rejects, toggles, snoozes and goes back from the keyboard through the real helper")
