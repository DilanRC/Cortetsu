#!/usr/bin/env python3
"""Runtime check of the launcher application grid (SUPER).

The real AppList.qml and Apps.qml run inside Quickshell against a private set
of application directories, so Quickshell's own scanner and file watcher do
the work.

What it proves:
- the grid is ordered by name, whatever order Quickshell's hash gives;
- a rescan caused by an unrelated file in a parent directory removes no cell,
  keeps the cell of an entry that exists in two directories and leaves the
  selection where it was;
- an application installed while the grid is open appears in its place and the
  selection stays on the same application;
- a new query selects the first result;
- actions and the calculator row, which have no id, still fill the grid.
"""
import os
import subprocess
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "modules"
import "modules/launcher"
import "modules/launcher/services"

ShellRoot {
    id: root

    property int step: 0
    property int scans: 0
    property int scansBefore: 0
    property int lowestCount: -1
    property var steamCell: null
    property string selectedId: ""
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME")

    function fail(message: string): void {
        console.error(`LAUNCHER_APPS_FAIL step=${step} ${message}`);
        Qt.exit(1);
    }

    function check(condition: bool, message: string): void {
        if (!condition)
            fail(message);
    }

    function shown(): var {
        const result = [];
        for (let index = 0; index < list.count; index++)
            result.push(list.itemAtIndex(index)?.modelData ?? null);
        return result;
    }

    function cellFor(id: string): var {
        for (let index = 0; index < list.count; index++) {
            const cell = list.itemAtIndex(index);
            if (cell?.modelData?.id === id)
                return cell;
        }
        return null;
    }

    function checkOrder(expected: var): void {
        const entries = shown();
        check(entries.every(entry => entry !== null), "a cell has no application");
        const names = entries.map(entry => entry.name);
        const sorted = [...entries].sort((a, b) => a.name.localeCompare(b.name) || a.id.localeCompare(b.id));
        check(entries.every((entry, index) => entry === sorted[index]), `not ordered by name: ${names}`);
        check(JSON.stringify(entries.map(entry => entry.id)) === JSON.stringify(expected),
            `shows ${entries.map(entry => entry.id)}, expected ${expected}`);
    }

    QtObject {
        id: state
        property bool launcher: true
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged(): void { root.scans++; }
    }

    Connections {
        target: list
        function onCountChanged(): void {
            if (root.lowestCount >= 0)
                root.lowestCount = Math.min(root.lowestCount, list.count);
        }
    }

    Process { id: touch; command: ["touch", `${root.dataHome}/recently-used.xbel`] }
    Process { id: twin }
    Process {
        id: remove
        command: ["rm", `${root.dataHome}/applications/late.desktop`]
    }
    Process {
        id: install
        command: ["cp", Quickshell.env("LAUNCHER_NEW_APP"), `${root.dataHome}/applications/new-app.desktop`]
    }

    Window {
        width: 800
        height: 480
        visible: true

        TextField { id: search }

        // Below the pointer, which rests at the origin and selects what it hovers.
        AppList {
            id: list
            y: 48
            width: 760
            height: 432
            search: search
            screenState: state
        }
    }

    Timer { interval: 20000; running: true; onTriggered: root.fail("timed out") }

    // Each step waits for its condition, then checks and starts the next change.
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (root.step === 0 && root.scans > 0 && list.count === 6 && root.cellFor("aa-last")) {
                root.checkOrder(["zz-first", "cc", "dd", "kk", "steam", "aa-last"]);
                root.check(list.currentIndex === 0, `the grid opened with ${list.currentIndex} selected`);
                // The expanded launcher's views (a local const once shadowed
                // favourites() and the Favoritos view threw).
                try {
                    root.check(Apps.browse("all").length === 6, "the Aplicaciones view lost applications");
                    root.check(Array.isArray(Apps.browse("favourites")), "the Favoritos view is not a list");
                    root.check(Array.isArray(Apps.browse("recent")), "the Recientes view is not a list");
                    root.check(Apps.browse("homeRest").length === 6 - Apps.favourites().length, "Inicio without favourites lost applications");
                } catch (error) {
                    root.check(false, `a launcher view threw: ${error}`);
                }
                list.point(3);
                root.selectedId = list.currentItem.modelData.id;
                root.steamCell = root.cellFor("steam");
                root.lowestCount = list.count;
                root.scansBefore = root.scans;
                touch.running = true;
                root.step = 1;
            } else if (root.step === 1 && root.scans > root.scansBefore) {
                root.check(root.lowestCount === 6, `the grid dropped to ${root.lowestCount} applications during a rescan`);
                root.check(root.steamCell !== null && root.cellFor("steam") === root.steamCell,
                    "the cell of an application present in two directories was rebuilt");
                root.check(root.steamCell.modelData?.name === "Steam", "the kept cell lost its application");
                root.check(list.currentIndex === 3, `a rescan moved the selection to ${list.currentIndex}`);
                root.checkOrder(["zz-first", "cc", "dd", "kk", "steam", "aa-last"]);
                install.running = true;
                root.step = 2;
            } else if (root.step === 2 && list.count === 7 && root.cellFor("new-app")) {
                root.checkOrder(["new-app", "zz-first", "cc", "dd", "kk", "steam", "aa-last"]);
                root.check(list.currentItem?.modelData?.id === root.selectedId,
                    `the selection left ${root.selectedId} for ${list.currentItem?.modelData?.id} (index ${list.currentIndex}) when an application was installed`);
                list.point(5);
                search.text = "st";
                root.step = 3;
            } else if (root.step === 3 && list.count === 1 && root.cellFor("steam")) {
                root.check(list.currentIndex === 0, "a new query did not select the first result");
                root.check(list.currentItem?.modelData?.id === "steam", "the query did not find Steam");
                list.openAppMenu(root.cellFor("steam").modelData, 80, 68);
                root.step = 6;
            } else if (root.step === 6) {
                const menu = Array.from(list.data).find(item => item.objectName === "launcherAppMenu");
                root.check(!!menu && menu.visible, "application menu did not open");
                if (menu?.path) {
                    root.check(menu.path === `${root.dataHome}/applications/steam.desktop`,
                        `menu resolved the wrong shortcut: ${menu.path}`);
                    // A shortcut in the user's folder that no package owns can
                    // only be removed as a shortcut (to the trash).
                    root.check(menu.backend === "shortcut" && menu.canUninstall,
                        `an unowned user shortcut is ${menu.backend}, removable ${menu.canUninstall}`);
                    root.check(menu.heading === "Steam", `the menu header reads ${menu.heading}`);
                    // Rows are real items; the favourite row toggles the preference.
                    const rows = [];
                    for (let i = 0; i < menu.count; i++) rows.push(menu.itemAt(i));
                    const favourite = rows.find(row => String(row?.text ?? "").includes("favoritos"));
                    root.check(!!favourite && favourite.iconName !== "", "the favourite row has no icon");
                    const before = CortetsuConfig.favouriteApps.includes("steam");
                    favourite?.triggered();
                    root.check(CortetsuConfig.favouriteApps.includes("steam") !== before, "the favourite row did nothing");
                    const uninstall = rows.find(row => String(row?.text ?? "").startsWith("Eliminar acceso directo"));
                    root.check(!!uninstall && uninstall.danger && uninstall.enabled, "the shortcut row is not an enabled danger row");
                    // Every row lights under the pointer, not only under the keys.
                    root.check(rows.filter(row => row?.iconName !== undefined).every(row => row.hoverEnabled), "a menu row ignores hover");
                    menu.close();
                    // Near the bottom-right corner the card opens inward, whole.
                    menu.popupAt(list.width - 4, list.height - 4);
                    root.check(menu.x + menu.width <= list.width + 1 && menu.y + menu.height <= list.height + 1 && menu.x >= 0 && menu.y >= 0,
                        `the menu left the list at the corner: ${menu.x},${menu.y} ${menu.width}x${menu.height} in ${list.width}x${list.height}`);
                    menu.close();
                    search.text = CortetsuConfig.actionPrefix;
                    root.step = 4;
                }
            } else if (root.step === 4 && list.state === "actions" && list.count > 2
                    && list.count === Actions.query(search.text).length && list.itemAtIndex(0)) {
                // Actions have no id: the model compares them by identity, as before.
                // Built-ins (since 54391510) and contexts come first; the
                // user's own two follow and are all still there. The grid
                // only builds the cells on screen, so those are the ones checked.
                root.check(root.shown().filter(action => action !== null).every(action => action?.name), "an action cell has no action");
                const names = Actions.query(search.text).map(action => action.name);
                root.check(names.includes("Apagar") && names.includes("Bloquear"), `the user's actions are missing: ${names}`);
                search.text = `${CortetsuConfig.actionPrefix}calc `;
                root.step = 5;
            } else if (root.step === 5 && list.state === "calc" && list.count === 1 && list.itemAtIndex(0)) {
                root.check(list.itemAtIndex(0).modelData === 0, "the calculator row lost its value");
                search.text = "delta";
                root.step = 7;
            } else if (root.step === 7 && list.state === "apps" && list.count === 2 && root.cellFor("dd")) {
                // The same two for one more letter: the choice is made, and what
                // arrives later for this text does not move Enter elsewhere.
                search.text = "delt";
                list.moveGridRight();
                root.selectedId = list.currentItem.modelData.id;
                install.command = ["cp", Quickshell.env("LAUNCHER_LATE_APP"), `${root.dataHome}/applications/late.desktop`];
                install.running = true;
                root.step = 8;
            } else if (root.step === 8 && list.count === 3 && root.cellFor("late")) {
                root.check(list.currentItem?.modelData?.id === root.selectedId, `a late result moved the selection to ${list.currentItem?.modelData?.id}`);
                // The chosen one goes: Enter must not run the row that took its place.
                list.point(root.cellFor("late").index);
                root.selectedId = "late";
                remove.running = true;
                root.step = 81;
            } else if (root.step === 81 && list.count === 2 && !root.cellFor(root.selectedId)) {
                root.check(list.currentIndex === -1 && !list.currentItem, `with the chosen one gone, ${list.currentItem?.modelData?.id} would run`);
                list.moveGridDown();
                root.check(list.currentIndex >= 0 && !!list.currentItem, "an arrow does not choose again");
                // No application is called that: an action is.
                search.text = "bloquear";
                root.step = 9;
            } else if (root.step === 9 && list.state === "palette" && list.count > 0) {
                root.check(Actions.palette("bloquear").length > 0, "no action for a word that names one");
                // An action, a page and, later, an application with one name:
                // each is itself, whoever answers first.
                search.text = ">paleta hardware";
                list.point(list.model.values.findIndex(item => item.id === "action:Hardware"));
                root.check(list.selectedKey === "action:Hardware", `the action is not there: ${list.model.values.map(item => item.id)}`);
                twin.command = ["cp", Quickshell.env("LAUNCHER_TWIN"), `${root.dataHome}/applications/twin.desktop`];
                twin.running = true;
                root.step = 91;
            } else if (root.step === 91 && list.model.values.some(item => item.id === "app:twin")) {
                root.check(list.currentItem?.modelData?.id === "action:Hardware", `its namesake took Enter: ${list.currentItem?.modelData?.id}`);
                list.point(list.model.values.findIndex(item => item.id === "app:twin"));
                twin.command = ["rm", `${root.dataHome}/applications/twin.desktop`];
                twin.running = true;
                root.step = 92;
            } else if (root.step === 92 && !list.model.values.some(item => item.id === "app:twin")) {
                root.check(!list.currentItem && list.vacated >= 0, `with the application gone, its namesake ${list.currentItem?.modelData?.id} would run`);
                search.text = "";
                root.step = 10;
            } else if (root.step === 10 && list.state === "apps" && list.count > 6) {
                console.log("LAUNCHER_APPS_PASS scans", root.scans);
                Qt.quit();
            }
        }
    }
}
"""

PREFERENCES = {"schema": 1, "hiddenApps": ["masked"], "actions": [
    {"name": "Apagar", "icon": "power_settings_new", "description": "Apaga el equipo", "command": ["true"]},
    {"name": "Bloquear", "icon": "lock", "description": "Bloquea la sesión", "command": ["true"]},
]}


def desktop(name: str, extra: str = "") -> str:
    return f"[Desktop Entry]\nType=Application\nName={name}\nExec=/bin/true\n{extra}"


with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-apps-") as raw:
    folder = Path(raw)
    build_tree(folder)
    (folder / "launcher-apps.qml").write_text(SHELL, encoding="utf-8")

    system = folder / "xdg/system/applications"
    user = folder / "xdg/user/applications"
    system.mkdir(parents=True)
    user.mkdir(parents=True)
    # Ids and names sort in opposite directions, and two applications share a name.
    for app_id, name in (("zz-first", "Alfa"), ("cc", "Delta"), ("dd", "Delta"), ("kk", "Mango"),
                         ("steam", "Steam"), ("aa-last", "Zulu"), ("masked", "Kilo")):
        (system / f"{app_id}.desktop").write_text(desktop(name), encoding="utf-8")
    (system / "background.desktop").write_text(desktop("Oculta", "NoDisplay=true\n"), encoding="utf-8")
    # The user copy shadows the system one, as a Steam or browser shortcut does.
    (user / "steam.desktop").write_text(desktop("Steam"), encoding="utf-8")
    new_app = folder / "new-app.desktop"
    new_app.write_text(desktop("Aardvark"), encoding="utf-8")

    (folder / "twin.desktop").write_text(desktop("Hardware"), encoding="utf-8")
    late_app = folder / "late.desktop"
    late_app.write_text(desktop("Delta"), encoding="utf-8")

    output, _ = run(folder, "launcher-apps.qml", "launcher-apps", preferences=PREFERENCES,
                    env={"XDG_DATA_HOME": str(user.parent), "XDG_DATA_DIRS": str(system.parent),
                         "LAUNCHER_NEW_APP": str(new_app), "LAUNCHER_LATE_APP": str(late_app), "LAUNCHER_TWIN": str(folder / "twin.desktop"),
                         "PATH": f"{ROOT / 'bin'}:{os.environ['PATH']}"}, timeout=60)
    assert "LAUNCHER_APPS_PASS" in output, output

    nested = user / "vendor/app.desktop"
    nested.parent.mkdir()
    nested.write_text(desktop("Nested app"), encoding="utf-8")
    (system / "vendor-app.desktop").write_text(desktop("System app"), encoding="utf-8")
    (user / "suffix.desktop.desktop").write_text(desktop("Suffix app"), encoding="utf-8")
    environment = {**os.environ, "XDG_DATA_HOME": str(user.parent), "XDG_DATA_DIRS": str(system.parent)}
    helper = ROOT / "bin/cortetsu-launcher-app-info"

    def lookup(app_id: str) -> subprocess.CompletedProcess:
        return subprocess.run([helper, app_id], env=environment, capture_output=True, text=True, timeout=5)

    # Unowned shortcuts in the user's folder can be removed as shortcuts.
    assert lookup("vendor-app").stdout.splitlines() == [str(nested), "shortcut", str(nested)]
    suffix = user / "suffix.desktop.desktop"
    assert lookup("suffix.desktop").stdout.splitlines() == [str(suffix), "shortcut", str(suffix)]
    # A Steam game uninstalls through Steam; a system entry nobody owns stays unremovable.
    (user / "Some Game.desktop").write_text(desktop("Some Game").replace("Exec=/bin/true", "Exec=steam steam://rungameid/105600"), encoding="utf-8")
    assert lookup("Some Game").stdout.splitlines() == [str(user / "Some Game.desktop"), "steam", "105600"]
    (system / "orphan.desktop").write_text(desktop("Orphan"), encoding="utf-8")
    assert lookup("orphan").stdout.splitlines() == [str(system / "orphan.desktop"), "", ""]
    assert lookup("../escape").returncode == 2
    (user / "vendor-app.desktop").write_text(desktop("Ambiguous app"), encoding="utf-8")
    result = lookup("vendor-app")
    assert result.returncode != 0 and not result.stdout, result

print("PASS: launcher application grid runtime")
