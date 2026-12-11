#!/usr/bin/env python3
"""The Alt+Tab variants (QML Next phase 3) with the real fonts and preferences.

Checks, in Quickshell with CortetsuConfig and a stand-in controller:

- «Clásico» (switcher/SwitcherIcons.qml) with one, five and forty windows,
  long titles, a special workspace, urgency and sound: no layout finding
  (components/LayoutAudit.js), the selection stays in view as it walks to
  the last window, `cardCentres()` reports the tiles in view, a click
  activates its window and the caption names the selected one;
- the Overview page's «Estilo de Alt+Tab» card picks the variant with the
  arrows and saves it beside another component's choice;
- SwitcherSurface loads only the chosen view, and only once shown.

The keyboard flow with the real compositor is test-cortetsu-switcher-runtime.py
(`--variant icons`).

    test-cortetsu-switcher-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import json
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import "modules"
import "modules/switcher" as Switcher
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
    function grab(item, name) {
        if (!out) return;
        grabbing++;
        item.grabToImage(r => { r.saveToFile(`${out}/switcher-variant-${name}.png`); root.grabbing--; });
    }
    function audit(item, what) {
        const findings = LayoutAudit.auditItem(item);
        verify(findings.length === 0, `${what}: no layout finding (${JSON.stringify(findings)})`);
    }

    function windows(count) {
        const classes = ["kitty", "firefox", "code", "org.gnome.Nautilus", "thunderbird", "obsidian"];
        const out = [];
        for (let i = 0; i < count; i++)
            out.push({
                address: `0x${i + 1}`,
                class: classes[i % classes.length],
                title: i === 1 ? "Un documento con un título larguísimo que no cabe de ninguna manera en la tira — Editor de texto" : `Ventana ${i + 1}`,
                monitor: i === 2 ? "HDMI-A-1" : "eDP-1",
                workspaceId: i === 3 ? -98 : (i % 9) + 1,
                workspaceName: i === 3 ? "special:scratch" : String((i % 9) + 1),
                urgent: i === 2,
                audio: i === 1
            });
        return out;
    }

    // What the views read from SwitcherController, and what they call.
    QtObject {
        id: controller
        property var entries: root.windows(5)
        property int index: 1
        readonly property var selected: index >= 0 && index < entries.length ? entries[index] : null
        property string focusedMonitor: "eDP-1"
        property var view: null
        property int activated: -1
        function advance(delta) { index = Math.max(0, Math.min(entries.length - 1, index + delta)); }
        function activate(position) { activated = position; }
    }

    // Opened backwards on forty windows: the index is the last before the
    // view exists, as Shift+Alt+Tab sets it.
    QtObject {
        id: backwards
        property var entries: root.windows(40)
        property int index: 39
        readonly property var selected: entries[index]
        property string focusedMonitor: "eDP-1"
        property var view: null
        function advance(delta) {}
        function activate(position) {}
    }
    property string hostedVariant: ""

    Window {
        id: window
        width: 1400; height: 900; visible: true
        color: CortetsuDesign.colorSumi

        Switcher.SwitcherIcons {
            id: icons
            x: (window.width - width) / 2; y: 20
            controller: controller
            maxWidth: window.width
        }

        // Hosted as SwitcherSurface hosts it: a Loader that picks the view.
        Loader {
            id: hosted
            x: 0; y: 300
            active: root.hostedVariant.length > 0
            sourceComponent: ({ strip: hostedStrip, icons: hostedIcons })[root.hostedVariant] ?? null
        }
        Component {
            id: hostedStrip
            Switcher.SwitcherStrip { controller: backwards; maxWidth: window.width }
        }
        Component {
            id: hostedIcons
            Switcher.SwitcherIcons { controller: backwards; maxWidth: window.width }
        }

        Item {
            id: settings
            x: 20; y: 420; width: 760; height: 460
            Sections.SwitcherVariantPicker {
                id: picker
                width: parent.width
            }
        }
    }

    function checkView(what) {
        audit(icons, what);
        const centres = icons.cardCentres();
        verify(centres.some(centre => centre.index === controller.index), `${what}: the selection is in view (${controller.index})`);
        const top = icons.mapToItem(null, 0, 0).y;
        verify(centres.every(centre => centre.y > top && centre.y < top + icons.height), `${what}: every reported tile is inside the panel`);
    }

    readonly property var steps: [
        () => CortetsuConfig.loaded,
        () => {
            verify(controller.view === icons, "the view registers itself for `switcher inspect`");
            const title = find(icons, "switcherTitle");
            verify(title.text.startsWith("Un documento"), `the caption names the selected window (${title.text})`);
            verify(title.contentWidth <= title.width + 0.5, "a long title elides in the caption");
            verify(find(icons, "switcherDetail").text.indexOf("con sonido") >= 0, "the caption says it plays sound");
            checkView("five windows");
            grab(window.contentItem, "five");
            return true;
        },
        () => {
            controller.index = 2;
            return true;
        },
        () => {
            const detail = find(icons, "switcherDetail").text;
            verify(detail.indexOf("HDMI-A-1") >= 0 && detail.indexOf("pide atención") >= 0, `another monitor and urgency read in the caption (${detail})`);
            controller.index = 3;
            return true;
        },
        () => {
            verify(find(icons, "switcherDetail").text.indexOf("Escritorio S") >= 0, "a special workspace reads as S");
            controller.entries = root.windows(1);
            controller.index = 0;
            return true;
        },
        () => {
            verify(icons.width >= 360, `one window still leaves room for its title (${icons.width})`);
            checkView("one window");
            controller.entries = root.windows(40);
            controller.index = 0;
            return true;
        },
        () => {
            verify(icons.columns === 10 && icons.rowsInView === 3, `forty windows: ten to a row, three rows in view (${icons.columns}×${icons.rowsInView})`);
            checkView("forty windows, first");
            controller.index = 39;
            return true;
        },
        () => {
            checkView("forty windows, last");
            grab(window.contentItem, "forty");
            const last = icons.cardCentres().find(centre => centre.index === 39);
            const local = icons.mapFromItem(null, last.x, last.y);
            events.mouseClick(icons, local.x, local.y, Qt.LeftButton, Qt.NoModifier, -1);
            return true;
        },
        () => {
            root.hostedVariant = "icons";
            return true;
        },
        () => hosted.status === Loader.Ready && hosted.item.cardCentres().length > 0,
        () => {
            verify(hosted.item.cardCentres().some(centre => centre.index === 39),
                "opened backwards on forty windows, the last one is in view");
            verify(backwards.view === hosted.item, "the view registers itself");
            verify(hosted.item.rowLength === hosted.item.columns, "up and down move a row");
            root.hostedVariant = "strip";
            return true;
        },
        () => hosted.status === Loader.Ready && backwards.view === hosted.item,
        () => {
            verify(hosted.item.rowLength === 1, "the strip is one row: up and down move one window");
            root.hostedVariant = "";
            return true;
        },
        () => {
            verify(backwards.view === null, "a closed view leaves no stale registration");
            return true;
        },
        () => {
            verify(controller.activated === 39, `a click activates its window (${controller.activated})`);
            audit(picker, "the Alt+Tab picker");
            const strip = find(picker, "switcherVariant-strip");
            const classic = find(picker, "switcherVariant-icons");
            verify(strip.selected && !classic.selected, "Tejido is the default");
            strip.forceActiveFocus();
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("switcher") === "icons",
        () => {
            verify(find(picker, "switcherVariant-icons").activeFocus, "the arrow moved to Clásico");
            verify(find(picker, "switcherVariant-icons").activeFocusOnTab
                && !find(picker, "switcherVariant-strip").activeFocusOnTab, "the Tab stop follows the choice");
            grab(window.contentItem, "picker");
            return CortetsuConfig.saveState === "saved";
        },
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
    surface = (ROOT / "modules/switcher/SwitcherSurface.qml").read_text(encoding="utf-8")
    loader = surface[surface.index("    Loader {"):surface.index("    Component {")]
    assert "active: window.controller.shown" in loader, "the view is built only once shown"
    assert 'CortetsuConfig.variantFor("switcher")' in loader and "?? strip" in loader, loader
    assert surface.count("SwitcherStrip {") == 1 and surface.count("SwitcherIcons {") == 1
    icons = (ROOT / "modules/switcher/SwitcherIcons.qml").read_text(encoding="utf-8")
    assert "ScreencopyView" not in icons, "Clásico captures no window"


def main():
    static_contract()
    with tempfile.TemporaryDirectory(prefix="cortetsu-switcher-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        preferences = {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="switcher-variants")
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "switcher": "icons"}}, saved.get("variants")
    print("PASS: Alt+Tab «Clásico» holds one to forty windows with no layout finding, keeps the selection in view, "
          "activates on click and captures nothing; the Overview page saves the choice beside the mini OSD's")


if __name__ == "__main__":
    main()
