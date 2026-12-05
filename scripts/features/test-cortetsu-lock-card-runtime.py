#!/usr/bin/env python3
"""The lock screen card on the offscreen platform, with a fake PAM object.

LockCard only reads PAM state; keys, focus and the release stay in
LockSurface and are covered by test-cortetsu-lock-runtime.py. This checks
what the card shows: the empty field, typed dots, a rejected attempt (red
edge, message, a shake that ends where it started), Caps Lock inside the
field and a long user name that stays inside the card.

Set CORTETSU_RENDER_DIR to keep a PNG of each state.
"""
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules/lock"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    property int grabs: 0
    property real shakeSeen: 0
    property int settle: 0
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("LOCK_FAIL", reason); else checks++; }
    function grab(name) {
        if (!renderDir) { grabs++; return; }
        card.grabToImage(r => { r.saveToFile(`${renderDir}/lock-${name}.png`); grabs++; });
    }
    function find(item, test) {
        if (test(item)) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, test); if (hit) return hit; }
        return null;
    }
    function meets(a, b) {
        const p = a.mapToItem(card, 0, 0), q = b.mapToItem(card, 0, 0);
        return p.x < q.x + b.width && q.x < p.x + a.width && p.y < q.y + b.height && q.y < p.y + a.height;
    }
    // At each size the field stays clear of everything that sits around it:
    // 1280x720 once had the usage cards (and the music card) on top of it.
    function layoutSteps() {
        const out = [];
        for (const size of [[1280, 720], [1366, 768], [1600, 900], [1920, 1080], [2560, 1440], [853, 480]]) {
            const w = size[0], h = size[1];
            out.push(() => { window.width = w; window.height = h; root.settle = 0; return true; });
            out.push(() => { root.settle += 1; return root.settle > 6 && !!find(card, c => c.objectName === "lockStatusBar"); });
            out.push(() => {
                const field = card.passwordField;
                const name = `${w}x${h}`;
                for (const id of ["lockStatusBar", "lockMedia", "lockMissed", "lockBubbles", "lockCenter"]) {
                    const item = find(card, c => c.objectName === id);
                    if (!item || !item.visible || item.height <= 0) continue;
                    verify(!meets(field, item), `${id} does not cover the password field at ${name}`);
                    const p = item.mapToItem(card, 0, 0);
                    verify(p.x >= 0 && p.y >= 0 && p.x + item.width <= w && p.y + item.height <= h, `${id} stays on screen at ${name}`);
                }
                // The music and missed cards show only with a player or a
                // notification, which the host may lack: their columns must
                // clear the field whether or not they are shown.
                const media = find(card, c => c.objectName === "lockMedia");
                const missed = find(card, c => c.objectName === "lockMissed");
                const fx = field.mapToItem(card, 0, 0).x;
                verify(media.mapToItem(card, media.width, 0).x <= fx, `the music card column clears the field at ${name}`);
                verify(missed.mapToItem(card, 0, 0).x >= fx + field.width, `the missed card column clears the field at ${name}`);
                const bar = find(card, c => c.objectName === "lockStatusBar");
                const controls = find(card, c => c.objectName === "lockSessionControls");
                if (bar.visible) verify(!meets(bar, controls), `the usage cards do not cover the session controls at ${name}`);
                if (h >= 1080) verify(bar.visible && bar.height >= 236, `two rows of usage cards fit at ${name} (${bar.height})`);
                if (h === 720) verify(bar.visible && bar.height >= 118, `one row of usage cards stays at ${name}`);
                return true;
            });
        }
        return out;
    }
    function shown(text) { return find(card, c => c.visible && c.opacity > 0 && c.text === text) !== null; }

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
        LockCard {
            id: card
            anchors.fill: parent
            pam: pam
            userLabel: "dilan"
            keyboardLayout: "Español (Latinoamérica)"
            batteryLabel: "Batería 86 %"
            networkLabel: "Casa"
        }
    }

    // The field's x offset while the shake runs.
    readonly property real nudge: card.passwordField.transform[0]?.x ?? 0
    onNudgeChanged: shakeSeen = Math.max(shakeSeen, Math.abs(nudge))

    readonly property var steps: [
        () => window.active && card.passwordField.width > 0,
        // Washi's ink is dark; what sits on the night sky must still read.
        () => { CortetsuDesign.themeTokens = ({ colorWashi: "#2b2620", colorOnSurfaceVariant: "#5c544a" }); return true; },
        () => { const clock = find(card, c => c.objectName === "lockClock");
                const hint = find(card, c => c.text === "Escribe para desbloquear · Intro confirma");
                verify(CortetsuDesign.contrast(clock.color, CortetsuDesign.colorScrim) >= 7, `clock reads on the sky with dark ink (${clock.color})`);
                verify(CortetsuDesign.contrast(hint.color, CortetsuDesign.colorScrim) >= 4.5, `hint reads on the sky with dark ink (${hint.color})`);
                CortetsuDesign.themeTokens = ({}); return true; },
        () => { verify(card.markPhase === "Ascended", `a locked session shows Ascended (${card.markPhase})`);
                verify(shown("Contraseña"), "an empty field says what goes in it");
                verify(!find(card, c => c.objectName === "lockCapsLock").visible, "no Caps Lock badge while it is off");
                grab("empty"); return true; },
        () => grabs === 1,
        () => { pam.buffer = "secret"; return true; },
        () => { verify(card.markPhase === "Ascended", "typing does not change the mark");
                verify((() => { const dots = find(card, c => c.objectName === "lockTypedDots"); return dots && dots.visible && dots.children.length >= 6; })(), "typed characters show as one dot each");
                grab("typing"); return true; },
        () => grabs === 2,
        // Enter: PAM takes the buffer and is checking; a previous error must not show.
        () => { pam.state = 3; pam.buffer = ""; pam.checking = true; return true; },
        () => { verify(shown("Comprobando…") && !shown("Contraseña incorrecta. Inténtalo de nuevo."),
                       "while PAM checks, the field says so and hides the old error");
                pam.checking = false; pam.flashMsg(); return true; },
        () => card.passwordField.transform[0].x === 0 && root.shakeSeen > 0,
        () => { verify(root.shakeSeen >= 6, `a rejected attempt shakes the field (${root.shakeSeen} px)`);
                verify(Qt.colorEqual(card.passwordField.border.color, CortetsuDesign.colorVermillion), "the field edge turns vermillion");
                verify(shown("Contraseña incorrecta. Inténtalo de nuevo."), "the message says what failed");
                verify(card.markPhase === "Monster", `a rejected attempt shows Monster (${card.markPhase})`);
                grab("failed"); return true; },
        () => grabs === 3,
        // Too many attempts used to be shadowed by the wrong-password text.
        () => { pam.state = 2; return true; },
        () => { verify(shown("Demasiados intentos. Espera antes de volver a probar.")
                       && !shown("Contraseña incorrecta. Inténtalo de nuevo."), "too many attempts has its own message");
                verify(card.markPhase === "Monster" && Qt.colorEqual(card.passwordField.border.color, CortetsuDesign.colorVermillion),
                       "and stays in the rejected state");
                pam.state = 1; return true; },
        () => { verify(shown("La autenticación no está disponible") && card.markPhase === "Ascended"
                       && !Qt.colorEqual(card.passwordField.border.color, CortetsuDesign.colorVermillion),
                       "an unavailable backend is not presented as a wrong password");
                pam.state = 0; card.accepted = true; return true; },
        () => { verify(card.markPhase === "Cosmic", "Cosmic shows only once PAM accepted");
                grab("accepted"); return true; },
        () => grabs === 4,
        () => { card.accepted = false; pam.state = 3; return true; },
        () => { verify(card.markPhase === "Monster", "acceptance is the only way to Cosmic");
                // Reduced motion: the rejection is still shown, nothing moves.
                CortetsuDesign.reducedMotion = true; root.shakeSeen = 0; pam.flashMsg(); return true; },
        () => { root.settle += 1; return root.settle > 5; },
        () => { verify(root.shakeSeen === 0 && shown("Contraseña incorrecta. Inténtalo de nuevo."),
                       `reduced motion shows the rejection without the shake (${root.shakeSeen} px)`);
                CortetsuDesign.reducedMotion = false; return true; },
        () => { root.shakeSeen = 0; pam.flashMsg(); return true; },
        () => root.shakeSeen > 0 && card.passwordField.transform[0].x === 0,
        () => { verify(true, "a second rejection shakes again");
                pam.state = 0; card.capsLock = true;
                card.userLabel = "Nombre de usuario extremadamente largo para una pantalla de bloqueo".repeat(2);
                window.width = 640; window.height = 720; return true; },
        () => { const badge = find(card, c => c.objectName === "lockCapsLock");
                verify(badge.visible && badge.text === "Bloq Mayús", "Caps Lock shows inside the field");
                const name = find(card, c => c.text === card.userLabel);
                const end = name.mapToItem(card, name.width, 0).x;
                verify(end <= 640, `a long user name stays on screen (${end})`);
                grab("caps-narrow"); return true; },
        () => grabs === 5
    ].concat(root.layoutSteps())

    Timer {
        interval: 60; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log(`LOCK_CARD_PASS ${root.checks}`); Qt.quit(); return; }
            root.busy = true;
            try { if (root.steps[root.step]()) root.step++; }
            catch (error) { console.log("LOCK_FAIL step", root.step, error); Qt.quit(); }
            root.busy = false;
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("LOCK_FAIL timeout at", root.step); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-lock-card-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    shutil.copy(ROOT / "base/services/VPN.qml", folder / "services/VPN.qml")
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    # offscreen draws no shader effects (the mark is one). To see it, point
    # WAYLAND_DISPLAY at a headless GL compositor and set CORTETSU_TEST_QPA=wayland.
    platform = os.environ.get("CORTETSU_TEST_QPA", "offscreen")
    env = {**os.environ, "QT_QPA_PLATFORM": platform, "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state"),
           "CORTETSU_RENDER_DIR": os.environ.get("CORTETSU_RENDER_DIR", "")}
    if platform == "offscreen":
        env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    # Visible-only checks (bubbles, music, missed) depend on the host's
    # battery, player and notifications; the rest always run.
    passed = re.search(r"LOCK_CARD_PASS (\d+)", output)
    assert passed and int(passed.group(1)) >= 73, output
    for marker in ("LOCK_FAIL", "TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output

print("PASS: the lock card shows the empty, typing, rejected, locked-out, unavailable and accepted states "
      "with the mark each one calls for, shakes on a rejection unless motion is reduced, "
      "keeps Caps Lock in the field and a long name on screen, and keeps the clock readable with dark theme ink")
