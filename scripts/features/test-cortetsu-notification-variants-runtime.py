#!/usr/bin/env python3
"""The notification popup variants (QML Next phase 3) with the real fonts and
preferences.

Checks, in Quickshell with CortetsuConfig:

- the Notifications page's «Estilo de los avisos» card draws the real card in
  both densities, two samples each, with no layout finding
  (components/LayoutAudit.js), the compact pair shorter than the full one;
- a click on a preview chooses its card (the sample takes no pointer), the
  arrows choose too, and the choice is saved beside another component's;
- the popup list (notifications/Wrapper.qml) passes the choice to its cards.

The card itself in both densities (lines, hover, opening) is
test-cortetsu-notice-cards-runtime.py.

    test-cortetsu-notification-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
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
        item.grabToImage(r => { r.saveToFile(`${out}/notification-variant-${name}.png`); root.grabbing--; });
    }
    function cards(screen) { return findAll(screen, item => item.dense !== undefined && item.summary !== undefined); }

    Window {
        id: window
        width: 800; height: 520; visible: true
        color: CortetsuDesign.colorSumi

        Sections.NotificationVariantPicker {
            id: picker
            x: 20; y: 20; width: 760
        }
    }

    readonly property var steps: [
        () => find(picker, "notificationVariant-compact")?.width > 0,
        () => {
            const findings = LayoutAudit.auditItem(picker);
            verify(findings.length === 0, `the picker: no layout finding (${JSON.stringify(findings)})`);
            const standard = find(picker, "notificationVariant-standard");
            const compact = find(picker, "notificationVariant-compact");
            verify(standard.selected && !compact.selected, "the full card is the default");
            const full = cards(standard), dense = cards(compact);
            verify(full.length === 2 && dense.length === 2, `two samples each (${full.length}, ${dense.length})`);
            verify(dense.every(card => card.dense) && full.every(card => !card.dense), "each preview draws its density");
            const height = list => list.reduce((sum, card) => sum + card.height, 0);
            verify(height(dense) < height(full) * 0.7, `the compact pair is shorter (${height(dense)} < ${height(full)})`);
            grab(window.contentItem, "default");
            // A click on the sample card chooses; the sample does not open.
            const sample = dense[0];
            const point = sample.mapToItem(window.contentItem, sample.width / 2, sample.height / 2);
            events.mouseClick(window.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, -1);
            verify(!sample.expanded, "the sample takes no click");
            return true;
        },
        () => CortetsuConfig.variantFor("notifications") === "compact",
        () => {
            verify(find(picker, "notificationVariant-compact").selected, "the click on the preview chose Compactos");
            find(picker, "notificationVariant-compact").forceActiveFocus();
            events.keyClick(Qt.Key_Left, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("notifications") === "standard",
        () => {
            verify(find(picker, "notificationVariant-standard").activeFocus, "the arrow moved back to Completos");
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("notifications") === "compact" && CortetsuConfig.saveState === "saved",
        () => { grab(window.contentItem, "compact"); return true; },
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
    wrapper = (ROOT / "modules/notifications/Wrapper.qml").read_text(encoding="utf-8")
    assert 'compact: CortetsuConfig.variantFor("notifications") === "compact"' in wrapper, "the popups follow the choice"
    content = (ROOT / "modules/sidebar/Content.qml").read_text(encoding="utf-8")
    # The history's card block, up to its first closing brace.
    start = content.index("NotificationComponents.Notification {")
    card = content[start:content.index("}", start)]
    assert "compact:" not in card, "the history keeps the full card"


def main():
    static_contract()
    with tempfile.TemporaryDirectory(prefix="cortetsu-notification-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        preferences = {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="notification-variants")
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "notifications": "compact"}}, saved.get("variants")
    print("PASS: the notification picker draws the real card in both densities with no layout finding, chooses by click "
          "on a preview or by arrow, and saves the choice beside the mini OSD's; the popups follow it and the history does not")


if __name__ == "__main__":
    main()
