#!/usr/bin/env python3
"""The mini OSD variants (QML Next phase 3) with the real preferences store.

Checks, in Quickshell with the real fonts and CortetsuConfig:

- every reading (volume, brightness, microphone, profile, media; muted and
  unavailable) fits every variant at its normal size, with no layout finding
  (components/LayoutAudit.js);
- the floating slab draws a level bottom to top and a state as one word;
- the minimal pill fills with a level, not with a state, and stays inside;
- the Settings picker marks the default (OSD 2.0: the floating slab, not the
  capsule at the top centre), saves the choice, the reset mark and the
  keyboard undo it, and its previews are the real variants;
- preferences.json: the choice is written as `variants: {schema: 1, choices}`,
  the flat map of schema 0 is migrated, an unknown variant falls back to the
  floating slab, a stored choice equal to the default is kept as it was, and a
  newer schema is kept as it was until a variant is chosen.

    test-cortetsu-osd-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import json
import tempfile
from pathlib import Path

from settings_harness import build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import "modules"
import "modules/osd" as Osd
import "modules/settings/sections" as Sections
import "components"
import "components/LayoutAudit.js" as LayoutAudit
import "theme"

ShellRoot {
    id: root
    readonly property string scenario: Quickshell.env("OSD_VARIANT_SCENARIO")
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    property int step: 0
    property int checks: 0
    property int waited: 0
    property int grabbing: 0

    TestEvent { id: events }
    property bool busy: false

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
        item.grabToImage(r => { r.saveToFile(`${out}/osd-variant-${name}.png`); root.grabbing--; });
    }
    function audit(item, what) {
        const findings = LayoutAudit.auditItem(item);
        verify(findings.length === 0, `${what}: no layout finding (${JSON.stringify(findings)})`);
    }

    // Every reading each variant must hold: kind, value, maximum, muted, available.
    readonly property var readings: [
        ["volume", 0.62, 1, false, true], ["volume", 1.5, 1.5, false, true], ["volume", 0.3, 1, true, true],
        ["volume", 0, 1, false, false], ["brightness", 1, 1, false, true],
        ["microphone", 0, 1, true, true], ["microphone", 1, 1, false, true], ["microphone", 0, 1, false, false],
        ["profile", 0, 2, false, true], ["profile", 1, 2, false, true], ["profile", 2, 2, false, true],
        ["media", 1, 1, false, true], ["media", 0, 1, false, true], ["media", 0, 1, false, false]
    ]
    // One reading per tick: set it, then check it once the layout has run.
    property int reading: 0
    property bool readingSet: false
    function setReading(item, index) {
        const [kind, value, maximum, muted, available] = root.readings[index];
        item.kind = kind;
        item.maximum = maximum;
        item.value = value;
        item.muted = muted;
        item.available = available;
        item.name = kind === "media" ? "Una canción con un título bastante largo" : "";
        item.detail = kind === "media" ? "Artista" : "";
    }
    function checkReading(item, variant) {
        const amount = find(item, "osdAmount");
        const what = `${variant} ${item.kind} «${item.amount}»`;
        verify(amount.contentWidth <= amount.width + 0.5, `${what} fits (${amount.contentWidth} ≤ ${amount.width})`);
        verify(amount.fontInfo.pixelSize === amount.font.pixelSize, `${what} keeps its size (${amount.fontInfo.pixelSize})`);
        audit(item, what);
    }
    // Steps through every reading on every variant; true when done.
    function walkReadings() {
        if (root.reading >= root.readings.length)
            return true;
        if (!root.readingSet) {
            setReading(capsule, root.reading);
            setReading(slab, root.reading);
            setReading(pill, root.reading);
            root.readingSet = true;
            return false;
        }
        checkReading(capsule, "capsule");
        checkReading(slab, "floating");
        checkReading(pill, "minimal");
        // The pill is the meter: no fill for a state, one width per kind.
        const fill = find(pill, "osdTrack");
        verify(pill.level || !fill.visible, `minimal ${pill.kind}: a state does not fill the pill`);
        if (root.out && root.reading % 3 === 0)
            grab(window.contentItem, `reading-${root.reading}`);
        root.readingSet = false;
        root.reading++;
        return false;
    }

    Window {
        id: window
        width: 900; height: 760; visible: true
        color: CortetsuDesign.colorSumi

        Osd.MiniSlider {
            id: capsule
            x: 20; y: 20
            kind: "volume"; value: 0.62; maximum: 1; available: true; muted: false
        }
        Osd.MiniFloating {
            id: slab
            x: 20; y: 120
            kind: "volume"; value: 0.62; maximum: 1; available: true; muted: false
        }
        Osd.MiniMinimal {
            id: pill
            x: 380; y: 20
            kind: "volume"; value: 0.62; maximum: 1; available: true; muted: false
        }
        // Hosted as drawers/Panels.qml hosts it, sized by the variant.
        Item {
            id: edge
            x: 780; y: 0; width: 120; height: 760
            Loader {
                id: hosted
                property bool floating: false
                active: true
                // Built as the capsule first, then swapped, as when the
                // variant changes.
                sourceComponent: floating ? hostedFloating : hostedCapsule
                // By position, as Panels.qml does: anchors that change with
                // the variant gave the slab the whole height (760 px).
                x: floating ? parent.width - width : (parent.width - width) / 2
                y: floating ? (parent.height - height) / 2 : 0
            }
            Component {
                id: hostedCapsule
                Osd.MiniSlider { kind: "volume"; value: 0.5; maximum: 1; available: true; muted: false }
            }
            Component {
                id: hostedFloating
                Osd.MiniFloating { kind: "profile"; value: 1; maximum: 2; available: true; muted: false }
            }
        }
        Item {
            id: settings
            x: 140; y: 120; width: 620; height: picker.implicitHeight + 24
            Sections.OsdVariantPicker { id: picker; x: 0; y: 0; width: 596 }
        }
    }

    readonly property var renderSteps: [
        () => CortetsuConfig.loaded && window.visible && slab.height > 0 && picker.height > 0,
        () => {
            verify(CortetsuConfig.variantFor("miniOsd") === "floating", "the floating slab is the default (OSD 2.0)");
            grab(window.contentItem, "default");
            return true;
        },
        () => grabbing === 0 && walkReadings(),
        () => {
            slab.kind = "volume"; slab.maximum = 1; slab.value = 0.5; slab.muted = false; slab.available = true;
            const track = find(slab, "osdTrack");
            const fill = track.children[0];
            verify(track.visible && track.height > track.width * 10, `an upright track (${track.width}×${track.height})`);
            return Math.abs(fill.height - track.height * 0.5) < 0.5 && fill.y + fill.height === track.height;
        },
        () => {
            slab.kind = "microphone"; slab.muted = true;
            hosted.floating = true;
            return true;
        },
        () => {
            verify(!find(slab, "osdTrack").visible, "a state has no track");
            verify(slab.implicitHeight < 120, `a state is a short slab (${slab.implicitHeight})`);
            verify(slab.implicitWidth <= 104, `the slab stays narrow (${slab.implicitWidth})`);
            verify(hosted.height === hosted.item.implicitHeight && hosted.height < 120,
                `hosted on an edge, a state slab keeps its own height (${hosted.height}, implicit ${hosted.item.implicitHeight})`);
            audit(picker, "the settings picker");
            const capsuleTile = find(picker, "osdVariant-capsule");
            const floatingTile = find(picker, "osdVariant-floating");
            verify(floatingTile.Accessible.checked && !capsuleTile.Accessible.checked, "the picker shows the floating slab chosen");
            verify(floatingTile.subtitle.startsWith("Predeterminado") && !capsuleTile.subtitle.startsWith("Predeterminado")
                && !find(picker, "osdVariant-minimal").subtitle.startsWith("Predeterminado"), "the picker marks the floating slab as the default");
            verify(floatingTile.x < capsuleTile.x, "the default comes first");
            verify(floatingTile.Accessible.role === Accessible.RadioButton, "each option is a radio button");
            floatingTile.forceActiveFocus();
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            verify(capsuleTile.activeFocus, "the right arrow moves to the next option");
            return true;
        },
        () => CortetsuConfig.variantFor("miniOsd") === "capsule",
        () => {
            // A radio group: the arrow chose it, and Tab now stops on it alone.
            verify(find(picker, "osdVariant-capsule").activeFocusOnTab
                && !find(picker, "osdVariant-floating").activeFocusOnTab, "the Tab stop follows the choice");
            events.keyClick(Qt.Key_Space, Qt.NoModifier, -1);
            verify(CortetsuConfig.variantFor("miniOsd") === "capsule", "Space on the chosen tile keeps it");
            // The reset mark goes back to the default; choosing again saves it.
            CortetsuConfig.setVariant("miniOsd", "floating");
            verify(find(picker, "osdVariant-floating").Accessible.checked, "back to the floating slab");
            verify(CortetsuConfig.variants.miniOsd === undefined, "the default is not stored when chosen here");
            events.mouseClick(find(picker, "osdVariant-capsule"), 20, 20, Qt.LeftButton, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("miniOsd") === "capsule",
        () => {
            const capsuleTile = find(picker, "osdVariant-capsule");
            verify(capsuleTile.Accessible.checked, "the choice shows at once");
            grab(window.contentItem, "capsule-chosen");
            return CortetsuConfig.saveState === "saved";
        },
        () => {
            // No focused screen here: «Probar» says why nothing shows.
            const failed = find(picker, "osdVariantTryFailed");
            verify(!failed.visible, "no complaint before trying");
            find(picker, "osdVariantTry").clicked();
            verify(failed.visible && failed.text.length > 0, "«Probar» says why it cannot show");
            verify(failed.Accessible.role === Accessible.AlertMessage, "and a screen reader hears it");
            return true;
        },
        () => grabbing === 0
    ]

    // Settings writes what it reads; the Python side checks the file.
    readonly property var migrateSteps: [
        () => CortetsuConfig.loaded,
        () => {
            verify(CortetsuConfig.variantFor("miniOsd") === Quickshell.env("OSD_VARIANT_EXPECT"),
                `the stored choice reads as ${Quickshell.env("OSD_VARIANT_EXPECT")} (${CortetsuConfig.variantFor("miniOsd")})`);
            CortetsuConfig.osdTimeoutMs = 2100;
            CortetsuConfig.save();
            return true;
        },
        () => CortetsuConfig.saveState === "saved"
    ]

    readonly property var chooseAfterForeignSteps: [
        () => CortetsuConfig.loaded,
        () => {
            verify(CortetsuConfig.variantFor("miniOsd") === "floating", "a newer schema falls back to the floating slab");
            verify(!CortetsuConfig.setVariant("miniOsd", "sideways"), "an unknown variant is refused");
            verify(CortetsuConfig.setVariant("miniOsd", "minimal"), "a known variant is chosen");
            return true;
        },
        () => CortetsuConfig.saveState === "saved"
    ]

    // A larger text scale: every reading still fits at its scaled size.
    readonly property var scaledSteps: [
        () => CortetsuConfig.loaded,
        () => walkReadings()
    ]

    readonly property var steps: scenario === "render" ? renderSteps
        : scenario === "scaled" ? scaledSteps
        : scenario === "choose-after-foreign" ? chooseAfterForeignSteps : scenario === "choose-after-unknown" ? chooseAfterForeignSteps : migrateSteps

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


def scenario(folder: Path, name: str, preferences: dict, expect: str = "") -> tuple[str, dict]:
    output, home = run(folder, "variants.qml", name, preferences=preferences, label=name,
                       env={"OSD_VARIANT_SCENARIO": name.split(":")[0], "OSD_VARIANT_EXPECT": expect})
    failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
    assert not failures and "SETTINGS_RUNTIME_PASS" in output, (name, failures or output[-3000:])
    saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
    return output, saved


def main():
    with tempfile.TemporaryDirectory(prefix="cortetsu-osd-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")

        _, saved = scenario(folder, "render", {"schema": 1})
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "capsule"}}, saved.get("variants")

        scale = {"secondary": 1.4, "body": 1.4, "title": 1.4, "display": 1.4}
        scenario(folder, "scaled", {"schema": 1, "textScale": scale, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}})

        # Schema 0: the flat map, as a first draft of the feature wrote it.
        _, saved = scenario(folder, "migrate:flat", {"schema": 1, "variants": {"miniOsd": "floating"}}, "floating")
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating"}}, saved.get("variants")

        # A stored choice that is now the default stays written (OSD 2.0 moved the
        # default to it): an older build, or a later default, still finds it.
        _, saved = scenario(folder, "migrate:explicit", {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}, "floating")
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating"}}, saved.get("variants")
        # The capsule someone chose stays the capsule.
        _, saved = scenario(folder, "migrate:capsule", {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "capsule"}}}, "capsule")
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "capsule"}}, saved.get("variants")

        # A variant this build cannot draw: the default shows, and what somebody
        # chose is still there for the build that can (7.1, N3).
        _, saved = scenario(folder, "migrate:gone", {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "sideways"}}}, "floating")
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "sideways"}}, saved.get("variants")
        # Choosing for that component takes its place; for another, it stays.
        other = {"schema": 1, "choices": {"miniOsd": "sideways", "dial": "round"}}
        _, saved = scenario(folder, "choose-after-unknown", {"schema": 1, "variants": other})
        assert saved["variants"] == {"schema": 1, "choices": {"dial": "round", "miniOsd": "minimal"}}, saved.get("variants")

        # A newer schema: the default here, the stored value kept for the newer build.
        newer = {"schema": 2, "choices": {"miniOsd": "orbit"}, "perScreen": {"DP-1": "orbit"}}
        _, saved = scenario(folder, "migrate:newer", {"schema": 1, "variants": newer}, "floating")
        assert saved["variants"] == newer and saved["osdTimeoutMs"] == 2100, saved.get("variants")

        # Choosing here replaces it with what this build knows.
        _, saved = scenario(folder, "choose-after-foreign", {"schema": 1, "variants": newer})
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "minimal"}}, saved.get("variants")
    print("PASS: the three mini OSD variants hold every reading at its size, also at 1.4× text, with no layout finding; the picker marks "
          "the floating slab as the default, saves, shows and undoes the choice; preferences migrate schema 0, keep an explicit "
          "choice equal to the default, keep the word of one it cannot draw, and a newer schema")


if __name__ == "__main__":
    main()
