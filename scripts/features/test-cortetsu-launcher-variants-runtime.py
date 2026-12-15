#!/usr/bin/env python3
"""The launcher variants (QML Next phase 3) with the real fonts and preferences.

Checks, in Quickshell with CortetsuConfig and a private set of applications:

- the Lanzador page's «Estilo del lanzador» card has no layout finding
  (components/LayoutAudit.js), chooses by click or arrow and saves the choice
  beside another component's;
- «Completo» builds the side columns on a wide screen; «Clásico» builds none of
  them, is one narrow column of rows with the favourites first and by name,
  orders the rest by «Ordenar», keeps the arrows on the selection, and has no
  layout finding either;
- in «Clásico» the palette keeps its categories and its rows fit, and emojis
  and schemes keep their grid;
- switching back while open brings the full launcher;
- closing the launcher, or switching its layout, leaves the list at the top
  with the first row selected.

    test-cortetsu-launcher-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import json
import os
import tempfile
from pathlib import Path

from settings_harness import build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import "modules"
import "modules/launcher"
import "modules/launcher/services"
import "modules/settings/sections" as Sections
import "components"
import "components/LayoutAudit.js" as LayoutAudit
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    property int step: 0
    property int checks: 0
    property int waited: 0
    property int grabbing: 0
    property bool busy: false
    property real standardWidth: 0

    TestEvent { id: events }

    function verify(value, reason) { if (!value) console.log("SETTINGS_FAIL", reason); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function grab(item, name) {
        if (!out) return;
        grabbing++;
        item.grabToImage(r => { r.saveToFile(`${out}/launcher-variant-${name}.png`); root.grabbing--; });
    }
    function grid() { return find(launcher, "launcherAppList"); }
    function ids() { return Array.from({ length: grid().count }, (_, i) => grid().itemAtIndex(i)?.modelData?.id ?? "?"); }
    function sides() { return ["launcherNav", "launcherSide", "launcherFavourites", "launcherListHeader"].filter(name => find(launcher, name) !== null); }

    QtObject {
        id: state
        property bool launcher: true
        property bool session: false
        property bool dashboard: false
    }

    Window {
        id: window
        width: 1600; height: 900; visible: true
        color: CortetsuDesign.colorSumi

        Content {
            id: launcher
            screenState: state
            panels: null
            maxHeight: 860
            anchors.horizontalCenter: parent.horizontalCenter
            width: implicitWidth
            height: implicitHeight
        }
    }
    Window {
        id: settings
        width: 800; height: 520; visible: true
        color: CortetsuDesign.colorSumi

        Sections.LauncherVariantPicker {
            id: picker
            x: 20; y: 20; width: 760
        }
    }

    readonly property var steps: [
        () => grid()?.count === 4 && find(picker, "launcherVariant-classic")?.width > 0 && sides().length === 4,
        () => {
            verify(find(picker, "launcherVariant-standard").selected, "the full launcher is the default");
            verify(launcher.showCategories && find(launcher, "launcherCategories")?.visible, "Completo shows its categories");
            const findings = LayoutAudit.auditItem(picker);
            verify(findings.length === 0, `the picker: no layout finding (${JSON.stringify(findings)})`);
            root.standardWidth = launcher.implicitWidth;
            grab(window.contentItem, "standard");
            grab(settings.contentItem, "picker");
            return true;
        },
        () => grabbing === 0,
        () => {
            const card = find(picker, "launcherVariant-classic");
            const point = card.mapToItem(settings.contentItem, card.width / 2, card.height / 2);
            events.mouseClick(settings.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("launcher") === "classic" && sides().length === 0
            && grid()?.count === 4 && grid().itemAtIndex(3),
        () => {
            verify(launcher.implicitWidth < 600 && launcher.implicitWidth < root.standardWidth * 0.75,
                `Clásico is narrow (${launcher.implicitWidth} against ${root.standardWidth})`);
            verify(grid().columns === 1 && grid().cellHeight === 44, `one column of rows (${grid().columns}, ${grid().cellHeight})`);
            verify(ids().join(",") === "bravo,zulu,alfa,mango", `the favourites lead by name, then the rest (${ids()})`);
            verify(!launcher.showCategories && !find(launcher, "launcherCategories")?.visible, "no categories while browsing");
            CortetsuConfig.launcherSort = "name-desc";
            return true;
        },
        () => ids().join(",") !== "bravo,zulu,alfa,mango",
        () => {
            verify(ids().join(",") === "bravo,zulu,mango,alfa", `«Ordenar» Z‑A orders only the rest (${ids()})`);
            CortetsuConfig.launcherSort = "name";
            return true;
        },
        () => ids().join(",") === "bravo,zulu,alfa,mango",
        () => {
            const search = find(launcher, "launcherSearch");
            search.forceActiveFocus();
            grid().currentIndex = 0;  // the pointer of the picker's click may rest on a row
            window.requestActivate();
            return true;
        },
        () => window.active,
        () => {
            events.keyClick(Qt.Key_Down, Qt.NoModifier, -1);
            verify(grid().currentIndex === 1, `Down moves one row (${grid().currentIndex})`);
            const findings = LayoutAudit.auditItem(launcher);
            verify(findings.length === 0, `Clásico: no layout finding (${JSON.stringify(findings)})`);
            grab(window.contentItem, "classic");
            return true;
        },
        () => grabbing === 0,
        () => { find(launcher, "launcherSearch").text = "man"; return true; },
        () => grid().count === 1,
        () => {
            verify(ids().join(",") === "mango", `search still searches (${ids()})`);
            find(launcher, "launcherSearch").text = `${CortetsuConfig.actionPrefix}paleta `;
            return true;
        },
        () => grid().state === "palette" && grid().count > 0,
        () => {
            verify(launcher.showCategories && find(launcher, "launcherCategories")?.visible, "the palette keeps its categories");
            verify(grid().columns === 1 && grid().cellHeight === 56, `the palette is one column of rows (${grid().columns}, ${grid().cellHeight})`);
            const findings = LayoutAudit.auditItem(launcher);
            verify(findings.length === 0, `Clásico palette: no layout finding (${JSON.stringify(findings)})`);
            grab(window.contentItem, "classic-palette");
            find(launcher, "launcherSearch").text = `${CortetsuConfig.actionPrefix}emoji `;
            return true;
        },
        () => grabbing === 0 && grid().state === "emoji",
        () => {
            verify(grid().columns === 8, `emojis keep their grid (${grid().columns})`);
            find(launcher, "launcherSearch").text = `${CortetsuConfig.actionPrefix}scheme `;
            return true;
        },
        () => grid().state === "scheme",
        () => {
            verify(grid().columns === 3, `schemes keep their grid (${grid().columns})`);
            find(launcher, "launcherSearch").text = "";
            settings.requestActivate();
            return true;
        },
        () => settings.active && grid().count === 4,
        () => {
            find(picker, "launcherVariant-classic").forceActiveFocus();
            events.keyClick(Qt.Key_Left, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("launcher") === "standard" && sides().length === 4,
        () => {
            verify(grid().columns > 1, "the grid is back");
            verify(Math.abs(launcher.implicitWidth - root.standardWidth) < 1, `its width too (${launcher.implicitWidth})`);
            const findings = LayoutAudit.auditItem(launcher);
            verify(findings.length === 0, `Completo: no layout finding (${JSON.stringify(findings)})`);
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("launcher") === "classic" && CortetsuConfig.saveState === "saved",
        // A short launcher, so that the last row is out of view.
        () => { launcher.maxHeight = 200; return true; },
        () => grid().height > 0 && grid().height < grid().contentHeight,
        () => {
            grid().currentIndex = 3;
            grid().positionViewAtIndex(3, GridView.Contain);
            verify(grid().contentY > 0, `the last row scrolls the list (${grid().contentY})`);
            state.launcher = false;
            return true;
        },
        () => {
            verify(grid().currentIndex === 0 && grid().contentY === 0,
                `closing leaves the list at the top (${grid().currentIndex}, ${grid().contentY})`);
            state.launcher = true;
            grid().currentIndex = 3;
            grid().positionViewAtIndex(3, GridView.Contain);
            CortetsuConfig.setVariant("launcher", "standard");
            return true;
        },
        () => !launcher.classic,
        () => {
            verify(grid().currentIndex === 0 && grid().contentY === 0,
                `the other layout starts at the top (${grid().currentIndex}, ${grid().contentY})`);
            CortetsuConfig.setVariant("launcher", "classic");
            return true;
        },
        () => launcher.classic && CortetsuConfig.saveState === "saved",
        () => grabbing === 0
    ]

    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log(`SETTINGS_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            root.busy = true;
            try {
                if (root.steps[root.step]()) { root.step++; root.waited = 0; }
                else if (++root.waited > 200) { console.log("SETTINGS_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) { console.log("SETTINGS_FAIL", `step ${root.step} threw: ${error}`); Qt.quit(); }
            root.busy = false;
        }
    }
}
"""


def main():
    with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        applications = folder / "xdg/applications"
        applications.mkdir(parents=True)
        # One category each, so that «Completo» shows its category row.
        for app_id, name, category in (("alfa", "Alfa", "Development"), ("bravo", "Bravo", "Network"),
                                       ("mango", "Mango", "Game"), ("zulu", "Zulu", "Office")):
            (applications / f"{app_id}.desktop").write_text(
                f"[Desktop Entry]\nType=Application\nName={name}\nExec=/bin/true\nCategories={category};\n",
                encoding="utf-8")
        preferences = {"schema": 1, "favouriteApps": ["zulu", "bravo"],
                       "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="launcher-variants",
                           env={"XDG_DATA_HOME": str(folder / "xdg"), "XDG_DATA_DIRS": str(folder / "none")})
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        for marker in ("TypeError", "ReferenceError", "Binding loop"):
            assert marker not in output, output
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "launcher": "classic"}}, saved.get("variants")
    print("PASS: the launcher picker has no layout finding and saves the choice; Clásico builds no side column, is one "
          "narrow list with favourites first by name and the rest by «Ordenar», the palette keeps its categories and emojis "
          "and schemes their grid, switching back brings the full launcher, and closing or switching starts at the top")


if __name__ == "__main__":
    main()
