#!/usr/bin/env python3
"""The reading before a sleep always gets an answer, with the real CortetsuPower (offscreen).

A helper that is missing and one that fails are both a lost reading. Without an answer the battery monitor would wait for ever, with
neither the sleep nor the notice.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SHELL = """import QtQuick
import Quickshell
import "services"

ShellRoot {
    property var said: []
    Connections {
        target: CortetsuPower
        function onVerified(now: var): void {
            said = said.concat([now.available]);
            if (said.length === 2) { console.log("LIVE " + JSON.stringify(said)); Qt.quit(); } else CortetsuPower.verify();
        }
    }
    Component.onCompleted: CortetsuPower.verify()
    Timer { interval: 6000; running: true; onTriggered: { console.log("LIVE " + JSON.stringify(["no answer", said])); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="ct-live-") as temporary:
    base = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, base / name)
    (base / "shell.qml").write_text(SHELL)
    probe = base / "home/.local/bin/cortetsu-hardware-probe"
    probe.parent.mkdir(parents=True)
    (base / "run").mkdir(mode=0o700)
    env = {**os.environ, "HOME": str(base / "home"), "QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(base / "run"),
           "XDG_STATE_HOME": str(base / "state"), "XDG_CONFIG_HOME": str(base / "config"), "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    for body, expected in ((None, [False, False]), ("exit 1", [False, False])):
        if body:
            probe.write_text(f"#!/bin/sh\n{body}\n")
            probe.chmod(0o755)
        run = subprocess.run(["quickshell", "-p", str(base / "shell.qml"), "--no-color"], env=env, text=True, capture_output=True, timeout=30)
        output = run.stdout + run.stderr
        said = next((json.loads(line.split("LIVE ", 1)[1]) for line in output.splitlines() if "LIVE " in line), None)
        assert said == expected, f"{body}: {said}\n{output[-2000:]}"

print("PASS: a battery reading that cannot be made is a lost reading, said once each time")
