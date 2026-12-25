#!/usr/bin/env python3
"""The Hub shape variants (QML Next phase 3, SurfaceRegistry `hub`) with the
real fonts and preferences.

Checks, in Quickshell with CortetsuConfig:

- Settings › Hub › «Forma del Hub» draws the real Hub (HubSample.qml) as
  islands and as one band with no layout finding (components/LayoutAudit.js);
- the band runs from the first group to the last (the whole edge when they
  are spread, only the groups when packed in a corner), every island sits inside it at the same
  place and size as in the islands Hub, and the islands inside it draw no
  ground of their own; the same holds on the four edges (bottom, top, left,
  right), for a compact Hub, with the three «Separación» and with a compact
  Hub on a side edge;
- the band stays inside the Hub's thickness with room for an engaged
  island's 2 px lean, and follows islands while they glide: an app closing
  in a corner Hub never leaves an island outside the band;
- a click on a preview chooses it, the arrows choose too, and the choice is
  saved beside another component's;
- BottomHub.qml passes the choice to its view, and the band takes the
  pointer (the input mask).

    test-cortetsu-hub-shape-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import json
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
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    property int step: 0
    property int checks: 0
    property int waited: 0
    property int grabbing: 0
    property bool busy: false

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
        item.grabToImage(r => { r.saveToFile(`${out}/hub-shape-${name}.png`); root.grabbing--; });
    }
    function cards(screen) { return findAll(screen, item => item.dense !== undefined && item.summary !== undefined); }

    // The ground an island or the band draws: its CortetsuIsland.
    function ground(item) { return find(item, "islandGround"); }
    function inside(inner, outer, view) {
        const a = inner.mapToItem(view, 0, 0), b = outer.mapToItem(view, 0, 0);
        return a.x >= b.x - 0.5 && a.y >= b.y - 0.5
            && a.x + inner.width <= b.x + outer.width + 0.5 && a.y + inner.height <= b.y + outer.height + 0.5;
    }
    function checkBand(hub, islandsHub, name) {
        const shown = hub.islands.filter(island => island.visible);
        const start = island => hub.vertical ? island.y : island.x;
        const end = island => start(island) + (hub.vertical ? island.height : island.width);
        const first = Math.min(...shown.map(start)), last = Math.max(...shown.map(end));
        const along = hub.vertical ? hub.band.height : hub.band.width;
        verify(hub.band.visible && start(hub.band) === first && along === last - first,
            `${name}: the band runs from the first group to the last (${start(hub.band)}+${along}, groups ${first}-${last})`);
        verify(ground(hub.band).color.a > 0 && ground(hub.band).border.width > 0, `${name}: the band draws its ground`);
        verify(!islandsHub.band.visible, `${name}: the islands Hub draws no band`);
        hub.islands.forEach((island, i) => {
            const twin = islandsHub.islands[i];
            if (!island.visible) return;
            verify(inside(island, hub.band, hub), `${name}: island ${i} sits inside the band`);
            verify(island.x === twin.x && island.y === twin.y && island.width === twin.width && island.height === twin.height,
                `${name}: island ${i} keeps its place and size (${island.x},${island.y} ${island.width}x${island.height})`);
            verify(ground(island).color.a === 0 && ground(island).border.color.a === 0,
                `${name}: island ${i} draws no ground of its own`);
            verify(ground(twin).color.a > 0, `${name}: an island alone draws its ground`);
            const across = hub.vertical ? island.width : island.height;
            verify((hub.vertical ? hub.band.width : hub.band.height) >= across + 4,
                `${name}: island ${i} leans 2 px inside the band`);
        });
        const bandFrom = hub.vertical ? hub.band.x : hub.band.y;
        const bandTo = bandFrom + (hub.vertical ? hub.band.width : hub.band.height);
        verify(bandFrom >= 0 && bandTo <= hub.thickness,
            `${name}: the band takes no more of the edge than the Hub (${bandFrom}-${bandTo} of ${hub.thickness})`);
    }
    function allInside(hub) {
        return hub.islands.every(island => !island.visible || inside(island, hub.band, hub));
    }

    Window {
        id: window
        width: 800; height: 560; visible: true
        color: CortetsuDesign.colorSumi

        Sections.HubShapePicker {
            id: picker
            x: 20; y: 20; width: 760
        }
    }

    Window {
        id: full
        width: 1400; height: 400; visible: true
        color: CortetsuDesign.colorSumi
        Sections.HubSample { id: islandsHub; width: 1400; y: 0 }
        Sections.HubSample { id: bandHub; width: 1400; y: 80; banded: true }
        Sections.HubSample { id: compactIslands; width: 1400; y: 160; compact: true }
        Sections.HubSample { id: compactBand; width: 1400; y: 240; compact: true; banded: true }
        // Packed in a corner the band wraps the groups, not the whole edge.
        Sections.HubSample { id: cornerIslands; anchor: "bottom-right"; width: 1400; y: 320; opacity: 0 }
        Sections.HubSample { id: cornerBand; anchor: "bottom-right"; banded: true; width: 1400; y: 320 }
        // Top edge and the three «Separación».
        Sections.HubSample { id: topIslands; anchor: "top-center"; width: 1400; y: 0; opacity: 0 }
        Sections.HubSample { id: topBand; anchor: "top-center"; banded: true; width: 1400; y: 0; opacity: 0 }
        Sections.HubSample { id: airyIslands; spacing: "airy"; width: 1400; y: 0; opacity: 0 }
        Sections.HubSample { id: airyBand; spacing: "airy"; banded: true; width: 1400; y: 0; opacity: 0 }
        Sections.HubSample { id: tightIslands; spacing: "compact"; anchor: "bottom-left"; width: 1400; y: 0; opacity: 0 }
        Sections.HubSample { id: tightBand; spacing: "compact"; anchor: "bottom-left"; banded: true; width: 1400; y: 0; opacity: 0 }
        // A corner Hub whose apps change: the islands glide, the band follows.
        Sections.HubSample { id: glideBand; anchor: "bottom-right"; banded: true; width: 1400; y: 0; opacity: 0 }
        // No group shown: no band. It lies under the first Hub, which is all it shows.
        Sections.HubSample { id: emptyBand; banded: true; width: 1400; y: 0; z: -1; modeVisible: false; appsVisible: false; trayVisible: false; statusVisible: false; mediaTrack: null }
    }

    Window {
        id: side
        width: 200; height: 900; visible: true
        color: CortetsuDesign.colorSumi
        Sections.HubSample { id: sideIslands; anchor: "middle-left"; width: thickness; height: 900 }
        Sections.HubSample { id: sideBand; anchor: "middle-left"; banded: true; x: 100; width: thickness; height: 900 }
        Sections.HubSample { id: rightIslands; anchor: "middle-right"; width: thickness; height: 900; opacity: 0 }
        Sections.HubSample { id: rightBand; anchor: "middle-right"; banded: true; width: thickness; height: 900; opacity: 0 }
        Sections.HubSample { id: sideCompactIslands; anchor: "middle-left"; compact: true; width: thickness; height: 900; opacity: 0 }
        Sections.HubSample { id: sideCompactBand; anchor: "middle-left"; compact: true; banded: true; width: thickness; height: 900; opacity: 0 }
    }
    property int glideTicks: 0

    readonly property var steps: [
        () => find(picker, "hubShape-band")?.width > 0 && bandHub.islands.every(i => i.width > 0)
            && sideBand.vertical && sideBand.islands.every(i => i.height > 0)
            // glide turns on 250 ms after the Hub is built (glideOn).
            && rightBand.vertical && glideBand.glide,
        () => {
            for (const [item, name] of [[picker, "the picker"], [full.contentItem, "the full-size Hubs"], [side.contentItem, "the side Hubs"]]) {
                const findings = LayoutAudit.auditItem(item);
                verify(findings.length === 0, `${name}: no layout finding (${JSON.stringify(findings)})`);
            }
            verify(find(picker, "hubShape-islands").selected, "Islas is the default");
            checkBand(bandHub, islandsHub, "standard");
            checkBand(compactBand, compactIslands, "compact");
            checkBand(sideBand, sideIslands, "side edge");
            checkBand(cornerBand, cornerIslands, "bottom-right corner");
            checkBand(topBand, topIslands, "top edge");
            checkBand(rightBand, rightIslands, "right edge");
            checkBand(sideCompactBand, sideCompactIslands, "compact side edge");
            checkBand(airyBand, airyIslands, "airy spacing");
            checkBand(tightBand, tightIslands, "compact spacing, bottom-left corner");
            verify(topBand.place.edge === "top" && rightBand.place.edge === "right", "the Hubs sit on the top and right edges");
            // Spread, the band spans the edge whatever the spacing; packed, it
            // wraps groups that sit closer together.
            verify(airyBand.band.width === airyBand.width - airyBand.edgeGap * 2 && tightBand.band.width < cornerBand.band.width,
                `the band follows «Separación» (${airyBand.band.width}; ${tightBand.band.width} < ${cornerBand.band.width})`);

            verify(cornerBand.band.width < cornerBand.width - cornerBand.edgeGap * 2 - 100, `the corner band wraps its groups (${cornerBand.band.width})`);
            verify(!emptyBand.band.visible, "with no group shown there is no band");
            verify(bandHub.thickness === islandsHub.thickness, "the band takes no more of the edge than the islands");
            grab(window.contentItem, "picker");
            grab(full.contentItem, "full");
            grab(side.contentItem, "side");
            const screen = find(find(picker, "hubShape-band"), "hubShapeScreen");
            const point = screen.mapToItem(window.contentItem, screen.width / 2, screen.height - 10);
            events.mouseClick(window.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, -1);
            return true;
        },
        () => {
            // An app closes in the corner Hub: its apps island shrinks and the
            // Modo island glides right (180 ms). The band must not leave it behind.
            glideBand.dockItems = glideBand.dockItems.slice(0, 1);
            return true;
        },
        () => {
            // Sampled while the islands glide and once they settle. The first
            // sample must catch Modo in flight, or the check proves nothing.
            if (glideTicks === 0)
                verify(glideBand.islands[0].x !== glideBand.modeAt, "the Modo island is still gliding at the first sample");
            verify(allInside(glideBand), `islands gliding stay inside the band (tick ${glideTicks})`);
            return ++glideTicks >= 6;
        },
        () => CortetsuConfig.variantFor("hub") === "band",
        () => {
            verify(find(picker, "hubShape-band").selected, "the click on the preview chose Clásica");
            find(picker, "hubShape-band").forceActiveFocus();
            events.keyClick(Qt.Key_Left, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("hub") === "islands",
        () => {
            verify(find(picker, "hubShape-islands").activeFocus, "the arrow moved back to Islas");
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("hub") === "band" && CortetsuConfig.saveState === "saved",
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
    assert "banded: CortetsuConfig.hubBandedOn(win.modelData)" in hub, "the Hub follows the choice"
    assert "bottomHubView.band.visible ? bottomHubView.band : null" in hub, "the band takes the pointer where it is drawn"
    controller = (ROOT / "modules/settings/SettingsController.qml").read_text(encoding="utf-8")
    hub_page = next(line for line in controller.splitlines() if "Densidad del Hub" in line)
    assert 'qsTr("Forma del Hub")' in hub_page, "a search for «Forma del Hub» finds the setting itself"


def main():
    static_contract()
    with tempfile.TemporaryDirectory(prefix="cortetsu-hub-shape-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        preferences = {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="hub-shape")
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "hub": "band"}}, saved.get("variants")
    print("PASS: the Hub shape picker draws the real Hub as islands and as one band with no layout finding; the band runs "
          "from the first group to the last with every island in place and groundless on the four edges, compact, with each spacing and packed in a corner, follows gliding islands, "
          "and none with no group; chosen by click or "
          "arrow and saved")


if __name__ == "__main__":
    main()
