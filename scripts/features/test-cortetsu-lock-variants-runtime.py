#!/usr/bin/env python3
"""The lock screen variants (QML Next phase 3), on the offscreen platform.

PAM is a plain QML double: no password is typed, no helper runs and faillock
is never touched. Checks:

- «Clásico» builds neither the sky, the mark nor any widget, keeps the same
  password field and its rejected and accepted states, shows the user, and a
  larger clock, with nothing covering the field at several sizes;
- «Escena» still builds them, and switching back and forth rebuilds;
- the Settings picker draws both cards with no layout finding, never starting
  the scene's widgets, chooses by arrow and saves the choice;
- LockSurface takes the variant from the preferences and nothing else changes:
  Pam.qml and Lock.qml never read it;
- LayoutAudit has no finding in either variant, at six resolutions, with the
  longest state (lockout and Caps Lock), on two monitors of different sizes at
  once, and again at scale 1.5; LockMissed (with notices) and LockMusicCard
  (without a player) are audited on their own, outside the card;
- modules/lock holds none of the geometry literals qml-geometry-debt.py detects
  (one binding per line, at its start).

    test-cortetsu-lock-variants-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import importlib.util
import json
import re
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import "modules"
import "modules/lock" as Lock
import "modules/settings/sections" as Sections
import "components/LayoutAudit.js" as LayoutAudit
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
    property int fullClock: 0

    TestEvent { id: events }

    function verify(value, reason) { if (!value) console.log("SETTINGS_FAIL", reason); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function shown(item, name) { const hit = find(item, name); return !!hit && hit.visible; }
    function clear(a, b) {
        const p = a.mapToItem(card, 0, 0), q = b.mapToItem(card, 0, 0);
        return !(p.x < q.x + b.width && q.x < p.x + a.width && p.y < q.y + b.height && q.y < p.y + a.height);
    }
    function grab(item, name) {
        if (!out) return;
        grabbing++;
        item.grabToImage(r => { r.saveToFile(`${out}/lock-variant-${name}.png`); root.grabbing--; });
    }
    readonly property var widgets: ["lockBubbles", "lockMedia", "lockMissed", "lockStatusBar", "lockMark"]
    // The sampling services Escena's usage cards hold while the lock is shown.
    readonly property var probes: ({ Cpu: Cpu, Gpu: Gpu, Memory: Memory, Storage: Storage, NetworkUsage: NetworkUsage })
    function probesHeld() { return Object.keys(probes).filter(name => probes[name].consumers > 0).map(name => `${name}=${probes[name].consumers}`); }
    // The scene is incubated asynchronously and a ServiceUse counts on
    // completion, after its siblings exist: wait (5 s at most) for the count.
    function settled(ready, reason) {
        if (ready()) { checks++; return true; }
        if (root.waited < 100) return false;
        verify(false, reason);
        return true;
    }

    readonly property var pamDouble: pam
    QtObject {
        id: pam
        property int state: 0
        property string buffer: ""
        property bool checking: false
        signal flashMsg()
    }

    Window {
        id: window
        width: 1280; height: 800; visible: true; color: CortetsuDesign.colorSumi
        Lock.LockCard {
            id: card
            anchors.fill: parent
            pam: pam
            userLabel: "dilan"
            batteryLabel: "Batería 86 %"
            networkLabel: "Casa"
        }
    }
    // The second monitor: its own card, up at the same time as the first.
    Window {
        id: second
        width: 1366; height: 768; visible: false; color: CortetsuDesign.colorSumi
        // Built only while it shows: a second scene would hold the probes.
        Loader {
            id: secondCard
            anchors.fill: parent
            active: second.visible
            sourceComponent: Lock.LockCard {
                pam: root.pamDouble
                classic: card.classic
                userLabel: "dilan"
                batteryLabel: "Batería 86 %"
                networkLabel: "Casa"
            }
        }
    }
    // The two wings of the scene, filled: in the card they need a player and notices.
    Window {
        id: wingsWindow
        width: 800; height: 600; visible: false; color: CortetsuDesign.colorSumi
        Lock.LockMusicCard { id: music; x: 20; y: 20 }
        Lock.LockMissed { id: missed; x: 420; y: 20 }
    }
    function audited(item, name) {
        const findings = LayoutAudit.auditItem(item);
        verify(findings.length === 0, `${name}: no layout finding (${JSON.stringify(findings)})`);
    }
    function auditSteps() {
        const out = [];
        for (const classic of [false, true]) {
            const variant = classic ? "Clásico" : "Escena";
            for (const size of [[1280, 720], [1366, 768], [1280, 800], [1920, 1080], [2560, 1440], [3840, 2160]]) {
                const name = `${variant} ${size.join("x")}`;
                out.push(() => { card.classic = classic; window.width = size[0]; window.height = size[1]; return true; });
                out.push(() => root.waited > 4 && card.height === size[1] && !!find(card, "lockSessionControls")
                    && !!find(card, "lockStatusBar") === !classic);
                out.push(() => { audited(card, name); pam.state = 2; card.capsLock = true; return true; });
                out.push(() => root.waited > 6);
                out.push(() => { audited(card, `${name}, lockout and Caps Lock`);
                    pam.state = 0; card.capsLock = false; pam.buffer = "abcdefghijkl"; return true; });
                out.push(() => root.waited > 2);
                out.push(() => { audited(card, `${name}, twelve dots`); pam.buffer = ""; return true; });
            }
            out.push(() => { second.visible = true; window.width = 1920; window.height = 1080; return true; });
            out.push(() => root.waited > 8 && secondCard.height === 768 && !!find(secondCard.item, "lockSessionControls"));
            out.push(() => { audited(card, `${variant} monitor 1 of 2`); audited(secondCard.item, `${variant} monitor 2 of 2`);
                second.visible = false; return true; });
        }
        out.push(() => {
            Notifs.list = [{ appName: "Una aplicación con un nombre larguísimo que no cabe", closed: false },
                           { appName: "Mensajes", closed: false }, { appName: "Mensajes", closed: false }];
            Notifs.revision++;
            wingsWindow.visible = true; return true;
        });
        out.push(() => root.waited > 8);
        out.push(() => {
            verify(missed.apps.length === 2 && missed.visible && missed.height > 0, "the notices are drawn");
            audited(missed, "LockMissed"); audited(music, "LockMusicCard");
            grab(wingsWindow.contentItem, "wings"); return true;
        });
        out.push(() => grabbing === 0);
        out.push(() => { Notifs.list = []; Notifs.revision++; wingsWindow.visible = false; card.classic = false; return true; });
        return out;
    }

    Window {
        id: settings
        width: 800; height: 420; visible: false; color: CortetsuDesign.colorSumi
        Sections.LockVariantPicker { id: picker; x: 20; y: 20; width: 760 }
    }

    function sizeSteps() {
        const out = [];
        for (const size of [[1280, 720], [1920, 1080], [853, 480], [640, 720]]) {
            out.push(() => { window.width = size[0]; window.height = size[1]; root.waited = 0; return true; });
            out.push(() => root.waited > 4 && card.height === size[1]);
            out.push(() => {
                const field = card.passwordField, name = size.join("x");
                for (const id of ["lockCenter", "lockSessionControls"]) {
                    const item = find(card, id);
                    verify(clear(field, item), `Clásico ${name}: ${id} does not cover the field`);
                    const p = item.mapToItem(card, 0, 0);
                    verify(p.x >= 0 && p.y >= 0 && p.x + item.width <= size[0] && p.y + item.height <= size[1], `Clásico ${name}: ${id} stays on screen`);
                }
                const battery = find(card, "lockBattery");
                if (battery.visible) verify(clear(field, battery) && clear(find(card, "lockSessionControls"), battery), `Clásico ${name}: the battery covers nothing`);
                const bottom = field.mapToItem(card, 0, field.height).y;
                verify(bottom <= size[1], `Clásico ${name}: the field stays on screen`);
                return true;
            });
        }
        return out;
    }

    readonly property var steps: [
        () => !!find(card, "lockStatusBar"),
        () => settled(() => probesHeld().length === 5, `Escena samples the machine (${probesHeld()})`),
        () => { verify(widgets.every(id => !!find(card, id)), "Escena builds its scene");
                root.fullClock = find(card, "lockClock").font.pixelSize;
                verify(!shown(card, "lockUser"), "Escena names the user top left, not under the clock");
                grab(window.contentItem, "standard"); return true; },
        () => grabbing === 0,
        () => { card.classic = true; return true; },
        () => !find(card, "lockStatusBar") && !!find(card, "lockSessionControls"),
        () => settled(() => probesHeld().length === 0, `Clásico holds no CPU, GPU, memory, disk or network probe (${probesHeld()})`),
        () => {
            for (const id of widgets) verify(!find(card, id), `Clásico does not build ${id}`);
            verify(find(card, "lockSkyLoader").item === null, "nor the sky");
            verify(find(card, "lockClock").font.pixelSize >= root.fullClock * 1.8, "its clock is much larger");
            verify(shown(card, "lockUser") && find(card, "lockUser").text === "dilan", "it says who is locked");
            verify(!shown(card, "lockBrand"), "without the brand row");
            verify(find(card, "lockBattery").visible === CortetsuPower.hasBattery, "the battery shows when there is one");
            pam.buffer = "abc"; return true;
        },
        () => { verify(shown(card, "lockTypedDots"), "typed characters show as dots");
                grab(window.contentItem, "classic"); return true; },
        () => grabbing === 0,
        // Pam.PamState: 0 ready, 1 Error (unavailable), 2 MaxTries, 3 Failed.
        () => { pam.buffer = ""; pam.state = 3; pam.flashMsg(); return true; },
        () => { verify(shown(card, "lockMessage") && find(card, "lockMessage").opacity === 1, "a rejection is said");
                verify(find(card, "lockMessage").text.includes("incorrecta"), "as a wrong password");
                verify(Qt.colorEqual(card.passwordField.border.color, CortetsuDesign.colorVermillion), "and the edge turns vermillion");
                pam.state = 2; return true; },
        () => { verify(find(card, "lockMessage").text.includes("Demasiados intentos"), "too many attempts is its own message");
                verify(card.rejected && !shown(card, "lockReady"), "and is a rejection, not a ready field");
                pam.state = 1; return true; },
        () => { verify(find(card, "lockMessage").text.includes("no está disponible"), "PAM unavailable is said");
                pam.state = 0; card.capsLock = true; return true; },
        () => { verify(shown(card, "lockCapsLock"), "Caps Lock shows in the field");
                verify(find(card, "lockMessage").opacity === 0, "a ready field says nothing wrong");
                card.capsLock = false; card.accepted = true; return true; },
        () => { verify(Qt.colorEqual(card.passwordField.border.color, CortetsuDesign.colorSuccess), "acceptance shows in the field");
                card.accepted = false; return true; }
    ].concat(root.sizeSteps()).concat(root.auditSteps()).concat([
        () => { card.classic = false; window.width = 1280; window.height = 800; return true; },
        () => !!find(card, "lockStatusBar") && !!find(card, "lockMark"),
        () => { window.visible = false; settings.visible = true; return true; },
        () => settings.active && find(picker, "lockVariant-classic")?.width > 0,
        () => {
            const findings = LayoutAudit.auditItem(picker);
            verify(findings.length === 0, `the picker: no layout finding (${JSON.stringify(findings)})`);
            verify(find(picker, "lockVariant-standard").selected, "Escena is the default");
            for (const id of ["lockStatusBar", "lockSessionControls", "lockMedia"])
                verify(!find(picker, id), `a preview never starts ${id}`);
            grab(settings.contentItem, "picker");
            find(picker, "lockVariant-standard").forceActiveFocus();
            events.keyClick(Qt.Key_Right, Qt.NoModifier, -1);
            return true;
        },
        () => CortetsuConfig.variantFor("lock") === "classic" && CortetsuConfig.saveState === "saved",
        () => grabbing === 0
    ])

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
    lock = ROOT / "modules/lock"
    surface = (lock / "LockSurface.qml").read_text(encoding="utf-8")
    assert 'classic: CortetsuConfig.variantFor("lock") === "classic"' in surface, "the surface follows the choice"
    # Authentication, the session lock and the release do not know about variants.
    for name in ("Pam.qml", "Lock.qml", "LockSessionControls.qml"):
        source = (lock / name).read_text(encoding="utf-8")
        assert "variantFor" not in source and "classic" not in source, name
    # The surface reads the choice once, only to pass it to the card.
    assert surface.count("variantFor") == 1, "LockSurface reads the variant only for LockCard"
    # The card only draws: it can neither release the lock nor answer PAM.
    card = (lock / "LockCard.qml").read_text(encoding="utf-8")
    # Code only: a comment or a «Desbloqueando…» string is not a call.
    card = re.sub(r"/\*.*?\*/|//[^\n]*", "", card, flags=re.S)
    card = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', card)
    # What it reads of PAM, and nothing else.
    used = set(re.findall(r"\bpam\s*\.\s*(\w+)", card))
    assert used <= {"state", "buffer", "checking"}, f"LockCard reads only PAM's state: {sorted(used)}"
    for pattern in (r"releaseAfterSuccess", r"successPending", r"\blocked\s*=(?!=)", r"\bunlock",
                    r"\bpam\s*\.\s*(accept|handleKey|abort|start|reset)\b", r"authenticationSucceeded"):
        assert not re.search(pattern, card), f"LockCard must not reach the release or PAM: {pattern}"


def geometry_contract() -> None:
    path = ROOT.parent / "scripts/verification/qml-geometry-debt.py"
    spec = importlib.util.spec_from_file_location("qml_geometry_debt", path)
    debt = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(debt)
    report = debt.scan(ROOT / "modules/lock")
    literals = report["literals"] + report["ornamental"]
    assert literals == 0, f"{literals} geometry literals in modules/lock: use CortetsuDesign tokens"


def main():
    static_contract()
    with tempfile.TemporaryDirectory(prefix="cortetsu-lock-variants-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "variants.qml").write_text(SHELL, encoding="utf-8")
        preferences = {"schema": 1, "variants": {"schema": 1, "choices": {"miniOsd": "floating"}}}
        output, home = run(folder, "variants.qml", "render", preferences=preferences, label="lock-variants")
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
        for marker in ("TypeError", "ReferenceError", "Binding loop", "is not a type"):
            assert marker not in output, output[-3000:]
        saved = json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8"))
        assert saved["variants"] == {"schema": 1, "choices": {"miniOsd": "floating", "lock": "classic"}}, saved.get("variants")
        # The same scenario on a scaled output.
        output, _ = run(folder, "variants.qml", "render", preferences=preferences, label="lock-variants-scaled",
                        env={"QT_SCALE_FACTOR": "1.5", "CORTETSU_RENDER_DIR": ""})
        failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
        assert not failures and "SETTINGS_RUNTIME_PASS" in output, ("scale 1.5", failures or output[-3000:])
    geometry_contract()
    print("PASS: Clásico builds no sky, mark or widgets and keeps the same field and states, clear at four sizes; "
          "the picker draws both without starting the scene's probes and saves the choice; PAM and the lock never read it")


if __name__ == "__main__":
    main()
