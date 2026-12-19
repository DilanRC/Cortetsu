#!/usr/bin/env python3
"""LidMonitor asks `cortetsu-display-transaction lid` for every cause, once per burst.

The real modules/LidMonitor.qml runs with a stand-in session (lidChanged,
resumed), a stand-in Hyprland (the monitor list) and a fake
~/.local/bin/cortetsu-display-transaction that records its arguments, so no
output is touched. It must ask at startup, after a lid event, a resume, an
output added or removed and a change of the setting (--policy on|off); a burst
of causes is one call; nothing is asked before CortetsuConfig.loaded; a cause that arrives while a call runs is answered once
more afterwards, never concurrently; an output list that did not change asks
nothing.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SESSION = """pragma Singleton
import QtQuick
QtObject {
    signal lidChanged
    signal resumed
    signal aboutToSleep
}
"""
HYPR = """pragma Singleton
import QtQuick
QtObject {
    property var monitors: ({ values: [{ name: "eDP-1" }] })
}
"""
CONFIG = """pragma Singleton
import QtQuick
QtObject { property bool lidInternalOffWithExternal: true; property bool loaded: false }
"""
SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property int step: 0
    LidMonitor { id: monitor; session: CortetsuSession; hypr: CortetsuHypr; wanted: CortetsuConfig.lidInternalOffWithExternal }
    function mark(name) { console.log("STEP", name); }
    Timer {
        interval: 900; repeat: true; running: true
        onTriggered: {
            root.step++;
            if (root.step === 1) { root.mark("before-load"); CortetsuSession.lidChanged(); CortetsuHypr.monitors = { values: [{ name: "eDP-1" }, { name: "DP-1" }] }; }
            else if (root.step === 2) { root.mark("loaded"); CortetsuConfig.loaded = true; }
            else if (root.step === 3) { root.mark("lid"); CortetsuSession.lidChanged(); CortetsuSession.lidChanged(); CortetsuSession.lidChanged(); }
            else if (root.step === 4) { root.mark("resume"); CortetsuSession.resumed(); }
            else if (root.step === 5) { root.mark("hotplug"); CortetsuHypr.monitors = { values: [{ name: "eDP-1" }, { name: "HDMI-A-1" }] }; }
            else if (root.step === 6) { root.mark("same"); CortetsuHypr.monitors = { values: [{ name: "eDP-1" }, { name: "HDMI-A-1" }] }; }
            else if (root.step === 7) { root.mark("off"); CortetsuConfig.lidInternalOffWithExternal = false; }
            else if (root.step === 8) { root.mark("burst"); CortetsuSession.lidChanged(); CortetsuSession.resumed(); }
            else if (root.step === 10) Qt.quit();
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-lid-monitor-") as temporary:
    folder = Path(temporary)
    (folder / "modules").mkdir()
    (folder / "services").mkdir()
    shutil.copy(ROOT / "modules/LidMonitor.qml", folder / "modules/LidMonitor.qml")
    (folder / "modules/CortetsuHypr.qml").write_text(HYPR)
    (folder / "modules/CortetsuConfig.qml").write_text(CONFIG)
    (folder / "services/CortetsuSession.qml").write_text(SESSION)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".local/bin").mkdir(parents=True)
    log = folder / "calls"
    fake = home / ".local/bin/cortetsu-display-transaction"
    # Records start and end so overlapping calls would show; answers like the real command.
    fake.write_text(f'#!/bin/sh\necho "start $*" >> {log}\nsleep 0.15\necho "end" >> {log}\n'
                    f'echo \'{{"ok":true,"action":"none"}}\'\n')
    fake.chmod(0o755)
    result = subprocess.run(
        ["quickshell", "-p", str(folder / "shell.qml")],
        env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home)},
        capture_output=True, text=True, timeout=30)
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    for marker in ("TypeError", "ReferenceError", " ERROR"):
        assert marker not in output, output
    lines = log.read_text().splitlines()

# Each call ends before the next starts.
depth = 0
for line in lines:
    depth += 1 if line.startswith("start") else -1
    assert 0 <= depth <= 1, lines
starts = [line.removeprefix("start ") for line in lines if line.startswith("start")]
# nothing before the preferences load; then startup, lid burst (3 events = 1 call), resume, hotplug, [same list = nothing], setting off, burst of two = 1 call.
assert starts == ["lid --policy on"] * 4 + ["lid --policy off"] * 2, starts
print("PASS: the lid monitor asks once per cause or burst, never overlaps, and passes the setting")
