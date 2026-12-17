#!/usr/bin/env python3
"""The lock sky moves on one slow clock and stops when the outputs are off.

The production LockSky runs offscreen. Changes of its `drift` are counted over
a window: a per-element animation changes it at the frame rate (60 Hz here,
144 Hz on the panel); the clock changes it at 20 Hz. With `animated: false`
(the idle DPMS has the outputs off) nothing changes, and the clouds and stars
keep their place until it is true again. Reduced motion freezes the sky as
before. LOCK_SKY_QML points at another copy of LockSky.qml (the "before" run).
"""
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
WINDOW_MS = 2000

SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules/lock"
import "theme"
import "components"

ShellRoot {
    id: root
    property int phase: 0
    property int drifts: 0
    property real maxStar: 0
    property real lastDrift: 0
    property real before: 0
    property var counts: ({})
    function stars(): var {
        const out = [];
        const walk = item => { if (item.objectName === "" && item.radius !== undefined && item.width < 4 && item.width > 0) out.push(item); for (const kid of item.children ?? []) walk(kid); };
        walk(sky);
        return out;
    }
    Window {
        width: 800; height: 600; visible: true; color: "black"
        LockSky { id: sky; anchors.fill: parent; animated: root.phase === 0 || root.phase === 3
            onDriftChanged: { root.drifts++; root.lastDrift = drift; }
            // The sky must also twinkle: some star leaves 0 while it runs.
            onClockMsChanged: { for (const s of root.stars()) root.maxStar = Math.max(root.maxStar, s.opacity); } }
    }
    function layers(item) { let n = item.layer?.enabled ? 1 : 0; for (const kid of item.children ?? []) n += layers(kid); return n; }
    // Grain is built only while it draws: a grainless panel holds no layer.
    Window { width: 200; height: 200; visible: true
        CortetsuInkPanel { id: plain; anchors.fill: parent; grain: 0 } }
    Window { width: 200; height: 200; visible: true
        CortetsuInkPanel { id: grained; anchors.fill: parent; grain: 0.1 } }
    function report(name) { root.counts[name] = root.drifts; root.drifts = 0; }
    Timer {
        interval: WINDOW; repeat: true; running: true
        onTriggered: {
            if (root.phase === 0) { root.report("running"); root.phase = 1; root.before = root.lastDrift; }
            else if (root.phase === 1) { root.report("dpms_off"); root.phase = 2; root.counts.held = root.lastDrift === root.before; }
            else if (root.phase === 2) { root.phase = 3; CortetsuDesign.reducedMotion = true; root.drifts = 0; }
            else {
                root.report("reduced");
                console.log("SKY " + JSON.stringify({ counts: root.counts, maxStar: root.maxStar, drift: root.lastDrift,
                    skyLayers: layers(sky), plainLayers: layers(plain), grainedLayers: layers(grained) }));
                Qt.quit();
            }
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("SKY_TIMEOUT"); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-lock-sky-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    override = os.environ.get("LOCK_SKY_QML")
    if override:
        shutil.copyfile(override, folder / "modules/lock/LockSky.qml")
    (folder / "shell.qml").write_text(SHELL.replace("WINDOW", str(WINDOW_MS)))
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    found = re.search(r"SKY (\{.*\})", output)
    assert found, output
    import json
    data = json.loads(found.group(1))
    counts, seconds = data["counts"], WINDOW_MS / 1000
    print(f"layers: sky {data['skyLayers']}, grainless panel {data['plainLayers']}, grained panel {data['grainedLayers']}")
    print(f"drift changes in {seconds:.0f} s: {counts}, max star opacity {data['maxStar']:.2f}")
    for marker in ("TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output
    # 20 Hz is 40 changes in 2 s; allow a late first tick and a catch-up one.
    assert 25 <= counts["running"] <= 50, f"the sky ticks at about 20 Hz, saw {counts['running'] / seconds:.0f} Hz"
    assert counts["dpms_off"] == 0 and counts["held"], "the sky does not move while the outputs are off"
    assert counts["reduced"] == 0, "reduced motion keeps the sky still"
    assert data["maxStar"] > 0.5, "stars still twinkle"
    assert data["skyLayers"] == 0 and data["plainLayers"] == 0, f"a panel without grain holds no grain layer: {data}"
    assert data["grainedLayers"] >= 1, f"a panel with grain still builds it: {data}"

print("PASS: the lock sky advances on one 20 Hz clock, twinkles, and stands still with the outputs off or with reduced motion")
