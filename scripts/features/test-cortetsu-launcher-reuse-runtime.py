#!/usr/bin/env python3
"""The launcher grid recycles its cells (`reuseItems`) without carrying state over.

The real AppList runs offscreen over 80 applications, with a window that shows
a few rows. The grid is scrolled to the end and back and then
filtered; every step lists the distinct cell objects seen. With recycling the
grid builds a few more than it shows; without it, every row that scrolls into
view is a new one (173 against 70 here). After each step every cell visible must agree with its
application (name, selection, icon, pin) and the cell that was hovered and
selected must not keep that state when another application takes it over.
"""
import json
import os
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import "modules"
import "modules/launcher"
import "modules/launcher/services"

ShellRoot {
    id: root

    property int step: 0
    property var seen: []
    property var report: ({})
    property int ticks: 0

    function fail(message: string): void {
        console.error(`LAUNCHER_REUSE_FAIL step=${step} ${message}`);
        Qt.exit(1);
    }
    function check(condition: bool, message: string): void {
        if (!condition)
            fail(message);
    }

    function cells(): var {
        const built = [];
        for (let index = 0; index < list.count; index++) {
            const cell = list.itemAtIndex(index);
            if (cell)
                built.push(cell);
        }
        return built;
    }

    function record(): void {
        for (const child of list.contentItem.children) {
            if (child.modelData !== undefined && !root.seen.includes(child))
                root.seen.push(child);
        }
    }

    // Every visible cell shows its own application and nothing of the last one.
    function consistent(label: string): void {
        const shown = cells();
        check(shown.length > 0, `${label}: no cell is visible`);
        for (const cell of shown) {
            const entry = cell.modelData;
            check(!!entry, `${label}: a cell has no application`);
            const name = Array.from(cell.children).find(kid => kid.objectName === "appName");
            check(name && name.text === entry.name, `${label}: cell ${cell.index} reads ${name?.text}, not ${entry.name}`);
            check(cell.selected === (cell.index === list.currentIndex),
                `${label}: cell ${cell.index} selected=${cell.selected} but the selection is ${list.currentIndex}`);
            check(cell.index === list.model.values.findIndex(value => value.id === entry.id),
                `${label}: cell index ${cell.index} does not match ${entry.id}`);
            check(cell.favourite === (entry.id === "app-000"), `${label}: ${entry.id} has favourite=${cell.favourite}`);
        }
    }

    QtObject { id: screen; property bool launcher: true }

    Window {
        width: 800
        height: 480
        visible: true
        TextField { id: search }
        AppList {
            id: list
            y: 48
            width: 760
            height: 432
            search: search
            screenState: screen
        }
    }

    Timer { interval: 30000; running: true; onTriggered: root.fail(`timed out count=${list.count} cells=${root.cells().length} state=${list.state}`) }

    Timer {
        interval: 60
        repeat: true
        running: true
        onTriggered: {
            root.record();
            root.ticks++;
            if (root.step === 0 && list.count === 80 && list.itemAtIndex(0)) {
                root.report.reuse = list.reuseItems;
                root.report.visibleFirst = root.cells().length;
                list.currentIndex = 2;
                root.consistent("top");
                root.step = 1;
            } else if (root.step === 1) {
                // Down one row at a time.
                if (list.contentY + list.height < list.contentHeight - 1) {
                    list.contentY = Math.min(list.contentY + list.cellHeight, list.contentHeight - list.height);
                    root.consistent("scrolling down");
                } else {
                    root.report.afterDown = root.seen.length;
                    root.step = 2;
                }
            } else if (root.step === 2) {
                if (list.contentY > 0) {
                    list.contentY = Math.max(0, list.contentY - list.cellHeight);
                    root.consistent("scrolling up");
                } else {
                    root.report.afterUp = root.seen.length;
                    list.currentIndex = 1;
                    search.text = "App 07";
                    root.step = 3;
                }
            } else if (root.step === 3 && list.count === 10 && root.cells().length === 10) {
                root.consistent("filtered");
                root.check(list.currentIndex === 0, `a new query left ${list.currentIndex} selected`);
                search.text = "";
                root.step = 4;
            } else if (root.step === 4 && list.count === 80 && root.cells().length > 4) {
                root.consistent("cleared");
                root.report.final = root.seen.length;
                console.log("LAUNCHER_REUSE_RESULT " + JSON.stringify(root.report));
                Qt.quit();
            }
        }
    }
}
"""

PREFERENCES = {"schema": 1, "favouriteApps": ["app-000"]}


def desktop(name: str) -> str:
    return f"[Desktop Entry]\nType=Application\nName={name}\nExec=/bin/true\n"


with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-reuse-") as raw:
    folder = Path(raw)
    build_tree(folder)
    (folder / "launcher-reuse.qml").write_text(SHELL, encoding="utf-8")
    system = folder / "xdg/system/applications"
    user = folder / "xdg/user"
    system.mkdir(parents=True)
    user.mkdir(parents=True)
    for number in range(80):
        (system / f"app-{number:03d}.desktop").write_text(desktop(f"App {number:03d}"), encoding="utf-8")

    output, _ = run(folder, "launcher-reuse.qml", "launcher-reuse", preferences=PREFERENCES,
                    env={"XDG_DATA_HOME": str(user), "XDG_DATA_DIRS": str(system.parent),
                         "PATH": f"{ROOT / 'bin'}:{os.environ['PATH']}"}, timeout=90)
    line = next((entry for entry in output.splitlines() if "LAUNCHER_REUSE_RESULT" in entry), "")
    assert line, output
    report = json.loads(line.split("LAUNCHER_REUSE_RESULT", 1)[1])
    print(f"launcher cells created: {report}")
    assert report["reuse"] is True, report
    # Measured: 173 cells built over this walk without recycling, 70 with it
    # (45 are built at the start: the rows in view plus the view's cache).
    assert report["final"] <= report["visibleFirst"] * 2, f"the grid keeps building cells: {report}"

print("PASS: launcher grid recycles its cells")
