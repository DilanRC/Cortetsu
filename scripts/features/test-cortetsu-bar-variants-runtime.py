#!/usr/bin/env python3
"""The Hub density variants (QML Next phase 3, SurfaceRegistry `bar`) with
the real fonts and preferences.

Checks, in Quickshell with CortetsuConfig:

- Settings › Hub › «Densidad del Hub» draws the real Hub (HubSample.qml) in
  both densities with no layout finding (components/LayoutAudit.js);
- the compact Hub is thinner (46 against 60 px at the default row height),
  shorter along its edge, every control still at least 36 px, and its clock
  has one line;
- a full-size Hub in each density fits its islands in its thickness with no
  layout finding;
- what stands clear of the Hub follows its thickness: the Hub's popouts
  (bar/popouts/Wrapper.qml) keep their 12 px gap above it, and the desktop
  widgets and drawer panels (HubMetrics.reserve, DesktopWidgets.reservedFor)
  reserve exactly what the compact Hub saves;
- a click on a preview chooses it, the arrows choose too, and the choice is
  saved beside another component's;
- BottomHub.qml passes the choice to its view.

    test-cortetsu-bar-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import json
import re
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import "modules"
import "modules/settings/sections" as Sections
import "components"
import "components/LayoutAudit.js" as LayoutAudit
import "modules/HubMetrics.js" as HubMetrics
import "modules/bar/popouts" as BarPopouts
import "services"
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    property int step: 0
    property int checks: 0
    property int waited: 0
    property int grabbing: 0
    property bool busy: false
    // What stands clear of the standard Hub: the popouts' offset and the
    // desktop widgets' reserve on the Hub's edge (bottom-center by default).
    property real standardOffset: -1
    property real standardReserve: -1

    TestEvent { id: events }

    function verify(value, reason) { if (!value) console.log("SETTINGS_FAIL", reason); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function findAll(item, test, out = []) {
        if (!item) return out;
        if (test(item)) out.push(item);
        for (const kid of item.children ?? []) findAll(kid, test, out);
        return out;
    }
    function grab(item, name) {
        if (!out) return;
        grabbing++;
        item.grabToImage(r => { r.saveToFile(`${out}/bar-variant-${name}.png`); root.grabbing--; });
    }
    function cards(screen) { return findAll(screen, item => item.dense !== undefined && item.summary !== undefined); }

    // Everything the pointer takes: Hub buttons, apps, tray icons, the
    // clock, workspace dots (along the Hub an idle dot is a 6 px mark; its
    // girth is the target) and the state chips.
    function controls(item) {
        const named = /^(dock-|tray-|workspace-[0-9]+$|hubClock$)/;
        return findAll(item, kid => kid.visible && kid.width > 0 && !kid.objectName.endsWith("-icon")
            && (kid.buttonSize !== undefined || named.test(kid.objectName)
                || kid.activeFocusOnTab === true && kid.Accessible.role === Accessible.Button));
    }
    function clockLines(hub) {
        const clock = find(hub, "hubClock");
        return findAll(clock, kid => kid.textSize !== undefined && kid.visible && kid.text.length > 0).length;
    }

    Window {
        id: window
        width: 800; height: 560; visible: true
        color: CortetsuDesign.colorSumi

        Sections.BarVariantPicker {
            id: picker
            x: 20; y: 20; width: 760
        }
    }

    // The Hub's popouts, as Panels.qml builds them, with nothing open.
    BarPopouts.Wrapper { id: popouts; screen: Quickshell.screens[0]; offsetScale: 1; visible: false }

    Window {
        id: full
        width: 1400; height: 200; visible: true
        color: CortetsuDesign.colorSumi
        Sections.HubSample { id: standardHub; width: 1400; y: 0 }
        Sections.HubSample { id: compactHub; width: 1400; y: 100; compact: true }
    }

    readonly property var steps: [
        () => find(picker, "barVariant-compact")?.width > 0 && compactHub.islands.every(i => i.width > 0),
        () => {
            let findings = LayoutAudit.auditItem(picker);
            verify(findings.length === 0, `the picker: no layout finding (${JSON.stringify(findings)})`);
            findings = LayoutAudit.auditItem(full.contentItem);
            verify(findings.length === 0, `the full-size Hubs: no layout finding (${JSON.stringify(findings)})`);
            verify(find(picker, "barVariant-standard").selected, "Normal is the default");
            verify(standardHub.thickness === HubMetrics.of(false, CortetsuDesign.rowHeight).hub && compactHub.thickness === 46,
                `thickness ${standardHub.thickness} → ${compactHub.thickness}`);
            const long = hub => hub.islands.reduce((sum, island) => sum + island.width, 0);
            verify(long(compactHub) < long(standardHub) * 0.9, `shorter along the edge (${long(compactHub)} < ${long(standardHub)})`);
            for (const island of compactHub.islands)
                verify(island.height <= compactHub.thickness, `an island fits the compact Hub (${island.height})`);
            const targets = controls(compactHub);
            verify(targets.length >= 12, `the controls were found (${targets.length})`);
            const small = targets.filter(c => /^workspace-/.test(c.objectName) ? c.height < 36 : c.width < 36 || c.height < 36);
            verify(small.length === 0, `every compact control is at least 36 px (${small.map(c => c.width + "x" + c.height)})`);
            verify(clockLines(standardHub) === 2 && clockLines(compactHub) === 1,
                `clock lines ${clockLines(standardHub)} → ${clockLines(compactHub)}`);
            standardOffset = popouts.bottomOffset;
            standardReserve = DesktopWidgets.reservedFor(Quickshell.screens[0].name).bottom;
            verify(standardReserve > 0, `the desktop widgets reserve the Hub's bottom edge (${standardReserve})`);
            verify(standardOffset === standardHub.thickness + CortetsuDesign.spacingStandard,
                `the popouts stand ${CortetsuDesign.spacingStandard} px above the standard Hub (${standardOffset})`);
            grab(window.contentItem, "picker");
            grab(full.contentItem, "full");
            const screen = find(find(picker, "barVariant-compact"), "barVariantScreen");
            const point = screen.mapToItem(window.contentItem, screen.width / 2, screen.height - 10);
            events.mouseClick(window.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("bar") === "compact",
        () => {
            verify(find(picker, "barVariant-compact").selected, "the click on the preview chose Compacta");
            verify(popouts.bottomOffset === compactHub.thickness + CortetsuDesign.spacingStandard,
                `the popouts follow the compact Hub (${standardOffset} → ${popouts.bottomOffset})`);
            const saved = standardHub.thickness - compactHub.thickness;
            const reserve = DesktopWidgets.reservedFor(Quickshell.screens[0].name).bottom;
            verify(standardReserve - reserve === saved,
                `the desktop widgets and panels reserve what the compact Hub saves (${standardReserve} → ${reserve}, ${saved} px)`);
            verify(HubMetrics.reserve(true, CortetsuDesign.rowHeight, CortetsuDesign.bottomHubHeight) === CortetsuDesign.bottomHubHeight - saved,
                "the drawer panels' reserve (HubMetrics.reserve) is the standard one less what the compact Hub saves");
            find(picker, "barVariant-compact").forceActiveFocus();
            events.keyClick(Qt.Key_Left, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("bar") === "standard",
        () => {
            verify(find(picker, "barVariant-standard").activeFocus, "the arrow moved back to Normal");
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("bar") === "compact" && CortetsuConfig.saveState === "saved",
        () => {
            // Hub Next: a screen's own density and shape win over the general
            // ones, in both directions, for the Hub and what stands clear of it.
            const screen = Quickshell.screens[0];
            const other = { name: "DP-9", model: "Otra", serialNumber: "9" };
            const saved = standardHub.thickness - compactHub.thickness;
            CortetsuConfig.setScreenOverride(screen, "hub.density", "standard");
            verify(!CortetsuConfig.hubCompactOn(screen) && CortetsuConfig.hubCompactOn(other),
                "Normal on this screen while every other follows Compacta");
            verify(popouts.bottomOffset === standardOffset, `the popouts follow their screen's density (${popouts.bottomOffset})`);
            verify(DesktopWidgets.reservedFor(screen.name).bottom === standardReserve,
                `the desktop widgets follow their screen's density (${DesktopWidgets.reservedFor(screen.name).bottom})`);
            CortetsuConfig.setVariant("bar", "standard");
            CortetsuConfig.setScreenOverride(screen, "hub.density", "compact");
            verify(CortetsuConfig.hubCompactOn(screen) && !CortetsuConfig.hubCompactOn(other),
                "Compacta on this screen while every other follows Normal");
            verify(popouts.bottomOffset === standardOffset - saved, `the popouts follow their screen's Compacta (${popouts.bottomOffset})`);
            verify(DesktopWidgets.reservedFor(screen.name).bottom === standardReserve - saved,
                `the desktop widgets follow their screen's Compacta (${DesktopWidgets.reservedFor(screen.name).bottom})`);
            CortetsuConfig.setScreenOverride(screen, "hub.shape", "band");
            verify(CortetsuConfig.hubBandedOn(screen) && !CortetsuConfig.hubBandedOn(other), "Clásica on this screen only");
            CortetsuConfig.setVariant("hub", "band");
            CortetsuConfig.setScreenOverride(screen, "hub.shape", "islands");
            verify(!CortetsuConfig.hubBandedOn(screen) && CortetsuConfig.hubBandedOn(other), "Islas on this screen while every other is Clásica");
            CortetsuConfig.forgetScreen(Object.keys(CortetsuConfig.screens)[0]);
            verify(CortetsuConfig.hubBandedOn(screen) && !CortetsuConfig.hubCompactOn(screen), "forgetting the screen returns it to the general choices");
            CortetsuConfig.setVariant("hub", "islands");
            CortetsuConfig.setVariant("bar", "compact");

            // The named rhythm (HubMetrics.pillGap) is what two neighbouring pills draw.
            const apps = findAll(standardHub, kid => /^dock-/.test(kid.objectName) && !kid.objectName.endsWith("-icon") && kid.visible)
                .sort((a, b) => a.x - b.x);
            verify(apps.length >= 2, `two app pills to measure (${apps.length})`);
            const pill = item => item.children.find(kid => kid.radiusValue !== undefined);
            const gap = pill(apps[1]).mapToItem(standardHub, 0, 0).x - pill(apps[0]).mapToItem(standardHub, pill(apps[0]).width, 0).x;
            verify(HubMetrics.pillGap === 8 && Math.abs(gap - HubMetrics.pillGap) < 0.01, `neighbouring pills stand pillGap apart (${gap})`);
            return true;
        },
        () => CortetsuConfig.saveState === "saved",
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


def static_contract() -> None:
    hub = (ROOT / "modules/BottomHub.qml").read_text(encoding="utf-8")
    assert "compact: CortetsuConfig.hubCompactOn(win.modelData)" in hub, "the Hub follows the choice"
    # Panels.qml needs the whole drawer window, so the runtime check covers the
    # reserve it reads (HubMetrics.reserve) and this pins that it reads it.
    panels = (ROOT / "modules/drawers/Panels.qml").read_text(encoding="utf-8")
    assert re.search(r"hubHeight:\s*HubMetrics\.reserve\(CortetsuConfig\.hubCompactOn\(root\.screen\),", panels), \
        "the drawer panels reserve by the Hub's density"
    # hubReserved and the notification center's two positions.
    assert panels.count("CortetsuDesign.bottomHubHeight") == 1 and panels.count("root.hubHeight") == 3, \
        "the drawer panels never reserve the standard Hub directly"


def main():
    static_contract()
    with tempfile.TemporaryDirectory(prefix="cortetsu-bar-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        preferences = {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        # A named output: a per-screen exception needs a screen it can key.
        screens = folder / "screens.json"
        screens.write_text(json.dumps({"screens": [{"name": "QA-1", "x": 0, "y": 0, "width": 1920, "height": 1080,
                                                    "logicalDpi": 96, "logicalBaseDpi": 96, "dpr": 1}]}), encoding="utf-8")
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="bar-variants",
                           env={"QT_QPA_PLATFORM": f"offscreen:configfile={screens}"})
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "bar": "compact"}}, saved.get("variants")
    print("PASS: the Hub density picker draws the real Hub in both densities with no layout finding; the compact Hub is "
          "thinner and shorter with 36 px controls and a one-line clock; its popouts, panels and desktop widgets stand "
          "clear of either density; it is chosen by click or arrow and saved")


if __name__ == "__main__":
    main()
