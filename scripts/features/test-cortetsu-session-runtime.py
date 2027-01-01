#!/usr/bin/env python3
"""Runtime check of the session menu against the real session/Content.qml.

The Hyprland adapter, preferences and lock controller are stand-ins that record
what the menu asks for, so nothing is locked, suspended or logged out.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

HYPR = """pragma Singleton
import QtQuick
QtObject {
    property bool usingLua: true
    property var dispatched: []
    function dispatch(request: string): void { dispatched = dispatched.concat([request]); }
    function exitHyprland(): bool { dispatch(usingLua ? "hl.dsp.exit()" : "exit"); return true; }
}
"""

CONFIG = """pragma Singleton
import QtQuick
QtObject { property bool transparencyEnabled: false
    // Mirrors CortetsuConfig: per-screen values fall back to the global one
    // and text keeps its role size (ADR-010, text scale by role).
    function forScreen(screen, path) { return path.split(".").reduce((o, k) => o?.[k], this); }
    function textPx(px) { return px; }
}
"""

SESSION = """pragma Singleton
import QtQuick
QtObject {
    property var answers: ({ suspend: "inhibited", hibernate: "na" })
    property var requested: []
    property int refreshes: 0
    function available(mode) { const a = answers[mode] ?? ""; return a === "" || a === "yes" || a === "challenge"; }
    function reason(mode) { return "unavailable:" + answers[mode]; }
    function request(mode) { if (!available(mode)) return false; requested = requested.concat([mode]); return true; }
    function refreshCapabilities() { refreshes++; }
}
"""

SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"
import "modules/session" as Session

ShellRoot {
    id: root
    property int checks: 0
    function verify(value, reason) { if (!value) { console.log("SESSION_FAIL", reason); return; } checks++; }

    QtObject { id: state; property bool session: true }
    QtObject {
        id: lock
        property int requests: 0
        property bool lockReady: false
        property QtObject lock: QtObject { property bool locked: false }
        function requestLock(): void { requests++; }
    }

    Session.Content { id: locked; width: 400; screenState: state; lockController: lock }
    Session.Content { id: unlocked; width: 400; screenState: state }

    // As the host keeps it: built closed.
    Item { Item { id: shelf; visible: false; Session.Content { width: 400; screenState: state } } }

    function action(id) { return locked.actions.find(item => item.id === id); }

    // Quit is only honoured once the configuration has finished loading.
    Timer { interval: 50; running: true; onTriggered: root.exercise() }

    function exercise() {
        locked.run(action("lock"));
        verify(lock.requests === 1, "lock asks the shell lock controller");
        verify(CortetsuHypr.dispatched.length === 0, "lock does not go through the compositor");
        verify(!state.session, "lock closes the menu");

        state.session = true;
        unlocked.run(action("lock"));
        verify(state.session, "a lock that cannot run keeps the menu open");
        verify(unlocked.failedAction === "lock", "a lock that cannot run is reported");

        locked.run(action("logout"));
        verify(CortetsuHypr.dispatched.length === 0, "logout needs a second activation");
        verify(locked.pendingAction === "logout", "logout is armed after the first activation");
        locked.run(action("logout"));
        verify(CortetsuHypr.dispatched.length === 1 && CortetsuHypr.dispatched[0] === "hl.dsp.exit()",
               "logout uses the Lua dispatcher");
        verify(!state.session, "logout closes the menu");

        // Sleep modes follow logind: refused ones are inert and say why.
        verify(CortetsuSession.refreshes === 2, "a menu built closed asks logind nothing");
        shelf.visible = true;
        verify(CortetsuSession.refreshes === 3, "opening the menu asks logind again");
        state.session = true;
        const before = lock.requests;
        locked.run(action("suspend"));
        verify(lock.requests === before && state.session, "an inhibited suspend does nothing");
        locked.run(action("hibernate"));
        locked.run(action("hibernate"));
        verify(locked.pendingAction === "" && state.session, "hibernate without support never arms");
        verify(!locked.available(action("hibernate")) && locked.available(action("reboot")),
               "only sleep modes depend on logind");
        CortetsuSession.answers = { suspend: "yes", hibernate: "na" };
        locked.run(action("suspend"));
        verify(lock.requests === before + 1 && CortetsuSession.requested.length === 0,
               "a supported suspend locks first and waits for the lock");
        lock.lockReady = true;
        locked.dispatchDeferred();
        verify(CortetsuSession.requested.join() === "suspend", "the lock releases exactly the suspend request");

        // Every row keeps the column's padding on both sides; before 2.1 the
        // rows were as wide as the column and overflowed its right padding.
        // Since the two groups (3.0) each row sits in its entry's Column, so
        // it is measured in the panel's own coordinates.
        const rows = locked.children
            .filter(child => child.modelData !== undefined)
            .map(entry => entry.children.find(child => child.title !== undefined))
            .filter(row => !!row);
        const placed = rows.map(row => row.mapToItem(locked, 0, 0).x);
        verify(rows.length === locked.actions.length && rows.every((row, i) => Math.abs(placed[i] - locked.leftPadding) < 0.5
            && Math.abs(locked.width - (placed[i] + row.width) - locked.rightPadding) < 0.5),
            `rows keep the padding on both sides: ${rows.map((row, i) => `${placed[i]}+${row.width}`).join(" ")}`);

        console.log("SESSION_RUNTIME_PASS", checks);
        Qt.quit();
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-session-test-") as temporary:
    folder = Path(temporary)
    shutil.copytree(ROOT / "components", folder / "components")
    (folder / "modules/session").mkdir(parents=True)
    shutil.copytree(ROOT / "theme", folder / "theme")
    shutil.copy(ROOT / "modules/CortetsuTypography.js", folder / "modules/CortetsuTypography.js")
    shutil.copy(ROOT / "modules/session/Content.qml", folder / "modules/session/Content.qml")
    (folder / "modules/CortetsuHypr.qml").write_text(HYPR)
    (folder / "modules/CortetsuConfig.qml").write_text(CONFIG)
    (folder / "services").mkdir()
    (folder / "services/CortetsuSession.qml").write_text(SESSION)
    (folder / "shell.qml").write_text(SHELL)
    result = subprocess.run(
        ["quickshell", "-p", str(folder / "shell.qml")],
        env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
        capture_output=True, text=True, timeout=20,
    )
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    assert "SESSION_FAIL" not in output, output
    assert "SESSION_RUNTIME_PASS 17" in output, output
    for marker in ("TypeError", "ReferenceError", " ERROR"):
        assert marker not in output, output

print("PASS: session lock uses the shell lock, logout uses the Lua dispatcher, failures stay visible")
