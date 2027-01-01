#!/usr/bin/env python3
"""A search that was left behind says nothing and leaves nothing (7.2 F11).

The helper is a double that is slow and, asked to stop, still writes its page:
the one before must not show up under the new search. Then the view goes while
one is in flight, and its process goes with it.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
HELPER = """#!/bin/sh
echo $$ >> "$HOME/pids"
page() { printf '{"event":"page","items":[{"id":"%s","thumbnail":"/x"}],"pages":1,"total":1}\\n' "$1"; printf '{"event":"thumb","id":"%s","path":"/t"}\\n' "$1"; }
[ "$1" = quick ] && { page quick; exit 0; }
trap 'page "$1"; exit 1' TERM
while :; do sleep 0.05; done
"""
SHELL = """
import QtQuick
import Quickshell
import "modules/wallpaper"

ShellRoot {
    id: shell
    property int step: 0
    property var seen: []
    property var query: loader.item
    readonly property var steps: [
        [() => !!query, () => { query.args = ["slow"]; query.run(); }],
        [() => query.loading, () => { query.args = ["slower"]; query.run(); query.args = ["quick"]; query.run(); }],
        [() => !query.loading && !query.pending && query.items.length > 0, () => { query.args = ["last"]; query.run(); }],
        [() => query.loading, () => { loader.active = false; }],
        [() => true, () => { console.log("SEEN", JSON.stringify(seen)); Qt.quit(); }]
    ]
    Loader {
        id: loader
        sourceComponent: WorkshopQuery {
            helper: Quickshell.env("HOME") + "/helper"
            onItemsChanged: shell.seen = shell.seen.concat(items.map(item => item.id))
            onErrorCodeChanged: if (errorCode) shell.seen = shell.seen.concat("error " + errorCode)
        }
    }
    // Long enough for the helper to have its trap.
    Timer {
        interval: 300; repeat: true; running: true
        onTriggered: if (shell.steps[shell.step][0]()) shell.steps[shell.step++][1]()
    }
}
"""

# The same guard is in the browser of Wallhaven, whose query is inside its view.
browser = (ROOT / "modules/wallpaper/WallhavenBrowser.qml").read_text()
assert "if (root.pending) return;" in browser, "Wallhaven también calla la búsqueda que se dejó"

with tempfile.TemporaryDirectory(prefix="cortetsu-query-") as temporary:
    folder = Path(temporary)
    (folder / "modules/wallpaper").mkdir(parents=True)
    (folder / "run").mkdir(mode=0o700)
    shutil.copy(ROOT / "modules/wallpaper/WorkshopQuery.qml", folder / "modules/wallpaper")
    (folder / "shell.qml").write_text(SHELL)
    (folder / "helper").write_text(HELPER)
    (folder / "helper").chmod(0o755)
    env = {**os.environ, "HOME": str(folder), "XDG_RUNTIME_DIR": str(folder / "run"), "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    done = subprocess.run(["quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=30)
    output = done.stdout + done.stderr
    left = [pid for pid in (folder / "pids").read_text().split() if Path(f"/proc/{pid}").exists()]
assert 'SEEN ["quick"]' in output, output
assert not left, f"consultas que siguen vivas: {left}"
print("PASS: una búsqueda que se deja no enseña su página ni deja su proceso")
