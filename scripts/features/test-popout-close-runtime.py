#!/usr/bin/env python3
"""The Hub popout wrapper closes once and never rewrites its own state.

The real bar/popouts/Wrapper.qml runs in Quickshell on the offscreen platform.
Its PopoutState is a double that counts the writes of `hasCurrent` and can lose
it: Qt 6.12.1 can free the property storage of a live object (QTBUG-152364),
and every later read gives false. onHasCurrentChanged used to answer that false
by writing true again, until the stack ended and no popout opened any more.

- close() on an attached popout keeps the anchor for the fade, then clears all;
- opening again during the fade cancels the close;
- closing twice does not postpone the end of the fade;
- a detached popout closes at once;
- with the property lost, opening costs one write and its reset, not a loop.

    test-popout-close-runtime.py
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
CHECKS = 12

# Same interface as PopoutState.qml plus the counter and the loss.
STATE = """import QtQuick
QtObject {
    property string currentName
    property bool hasCurrent
    property var screen: null
    property bool keyboardHeld: false
    signal detachRequested(mode: string)
    signal closeRequested()
    function close(): void { closeRequested(); }
    onHasCurrentChanged: {
        Probe.writes++;
        if (Probe.lost && hasCurrent && Probe.writes < 500)
            hasCurrent = false;
    }
}
"""
PROBE = """pragma Singleton
import QtQuick
QtObject { property int writes: 0; property bool lost: false }
"""

SHELL = r"""import QtQuick
import QtQuick.Window
import Quickshell
import "modules/bar/popouts" as P
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property real closedAt: 0
    function verify(value, reason) { if (!value) console.log("POPOUT_FAIL", reason); else checks++; }
    function attach(name) {
        wrapper.cancelClose();
        wrapper.bottomAnchorCenter = 400;
        wrapper.bottomAttached = true;
        wrapper.currentName = name;
        wrapper.hasCurrent = true;
    }

    Window {
        width: 800; height: 600; visible: true
        P.Wrapper { id: wrapper; screen: Quickshell.screens[0]; offsetScale: 0 }
    }

    readonly property var steps: [
        () => { attach("none"); wrapper.close();
                verify(wrapper.hasCurrent && wrapper.closing && wrapper.bottomAnchorCenter === 400, "the fade keeps the anchor");
                attach("none");
                verify(wrapper.hasCurrent && !wrapper.closing, "opening again cancels the close");
                P.Probe.writes = 0;
                closedAt = Date.now(); wrapper.close(); return true; },
        () => { if (wrapper.hasCurrent) { wrapper.close(); return Date.now() - closedAt > 3000; } return true; },
        () => { verify(!wrapper.hasCurrent && !wrapper.closing, "a repeated close still ends");
                verify(wrapper.currentName === "" && !wrapper.bottomAttached && wrapper.bottomAnchorCenter === -1, "the end clears the anchor");
                verify(P.Probe.writes === 1, `one write per close (${P.Probe.writes})`);
                return true; },
        () => { wrapper.detach("winfo");
                verify(wrapper.hasCurrent && wrapper.isDetached, "detached");
                wrapper.close();
                verify(!wrapper.hasCurrent && !wrapper.isDetached && !wrapper.closing, "a detached popout closes at once");
                return true; },
        () => { P.Probe.writes = 0; P.Probe.lost = true;
                attach("none");
                verify(P.Probe.writes <= 2, `a lost property is not rewritten (${P.Probe.writes} writes)`);
                verify(!wrapper.closing, "nor does it start a close");
                wrapper.close();
                verify(!wrapper.hasCurrent && !wrapper.bottomAttached, "it still closes");
                P.Probe.lost = false;
                attach("none");
                verify(wrapper.hasCurrent && wrapper.bottomAttached, "and it opens again when the property is back");
                wrapper.close(); return true; },
        () => { if (wrapper.hasCurrent) return false; verify(wrapper.currentName === "", "and closes"); return true; }
    ]
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            if (root.step >= root.steps.length) { console.log(`POPOUT_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            if (root.steps[root.step]()) root.step++;
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("POPOUT_FAIL timeout at", root.step); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-popout-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    popouts = folder / "modules/bar/popouts"
    (popouts / "PopoutState.qml").write_text(STATE)
    (popouts / "Probe.qml").write_text(PROBE)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "QS_DISABLE_CRASH_HANDLER": "1",
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert f"POPOUT_RUNTIME_PASS {CHECKS}" in output, output[-6000:]
    for marker in ("POPOUT_FAIL", "RangeError", "TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output[-6000:]

print(f"PASS: the Hub popout wrapper closes once and never loops ({CHECKS} checks)")
