#!/usr/bin/env python3
"""The lock's ambient motion follows one slow clock and stops with the outputs.

The real LockCard runs offscreen. Changes of three properties are counted over
a window: the sky's `drift`, the rotation of a ring round the mark and the wave
of a usage card. With one animation each they changed at the frame rate (60 Hz
here, 144 Hz on the panel and 60 on the HDMI); on the lock's clock they change
at 20 Hz. With the outputs off (`CortetsuHypr.idleDpmsOff`) and with reduced
motion nothing changes, and the motion resumes from where it was. Music makes
the rings turn three times as fast without a jump. A panel without grain holds
no grain layer (the sky's 14 clouds). LOCK_MOTION_ROOT points at another copy
of the `cortetsu` tree (the "before" run).
"""
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(os.environ.get("LOCK_MOTION_ROOT") or Path(__file__).resolve().parents[2] / "cortetsu")
WINDOW_MS = 2000

SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules"
import "modules/lock"
import "components"
import "theme"

ShellRoot {
    id: root
    property int step: 0
    property int waited: 0
    property var sky: null
    property var hole: null
    property var ring: null
    property var wave: null
    property var counts: ({ sky: 0, ring: 0, wave: 0 })
    property var result: ({})
    property real mark: 0
    property real turnMark: 0
    property real clockMark: 0
    QtObject { id: pam; property int state: 0; property string buffer: ""; property bool checking: false; signal flashMsg() }

    function find(item, test) {
        if (test(item)) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, test); if (hit) return hit; }
        return null;
    }
    function layers(item) { let n = item.layer?.enabled ? 1 : 0; for (const kid of item.children ?? []) n += layers(kid); return n; }

    Window {
        width: 1280; height: 800; visible: true; color: "black"
        LockCard { id: card; anchors.fill: parent; pam: pam; userLabel: "dilan"; networkLabel: "Casa" }
    }
    Window {
        width: 200; height: 200; visible: true
        CortetsuInkPanel { id: plain; anchors.fill: parent; grain: 0 }
    }
    Window {
        width: 200; height: 200; visible: true
        CortetsuInkPanel { id: grained; anchors.fill: parent; grain: 0.1 }
    }

    function locate() {
        root.sky = find(card, i => i.drift !== undefined && i.centerY !== undefined);
        root.hole = find(card, i => i.tone !== undefined && i.playing !== undefined);
        root.ring = root.hole ? find(root.hole, i => i.modelData !== undefined && i.rotation !== undefined) : null;
        root.wave = find(card, i => i.wavePeriodMs !== undefined);
        return root.sky && root.hole && root.ring && root.wave;
    }
    // A usage card waves only between empty and full.
    // The clock's id must not shadow LockCard.ambient (the dimmed state): the
    // card is at full opacity, and dims to 0.3 when ambient. Without motion the
    // Behavior on secondaryOpacity is immediate, so the value can be read at
    // once. Assigning reducedMotion replaces its binding, which is harmless in
    // this isolated process.
    function checkAmbientOpacity() {
        CortetsuDesign.reducedMotion = true;
        root.result.opacity = card.secondaryOpacity;
        card.ambient = true;
        root.result.dimmed = card.secondaryOpacity;
        card.ambient = false;
        CortetsuDesign.reducedMotion = false;
    }
    // Stars twinkle: some leaves 0 while the sky runs. Sampled at each tick of the clock.
    function watchStars() {
        const stars = [];
        const walk = item => { if (item.radius !== undefined && item.width > 0 && item.width < 4) stars.push(item); for (const kid of item.children ?? []) walk(kid); };
        walk(root.sky);
        root.starItems = stars;
        const sample = Qt.createQmlObject("import QtQuick; Connections { property var hit; ignoreUnknownSignals: true; function onClockMsChanged() { if (hit) hit(); } }", root);
        sample.hit = () => { for (const star of root.starItems) root.maxStar = Math.max(root.maxStar, star.opacity); };
        sample.target = root.sky;
    }
    function wire() {
        const make = (target, signal, name) => {
            const object = Qt.createQmlObject(`import QtQuick; Connections { property var hit; ignoreUnknownSignals: true; function on${signal}Changed() { if (hit) hit(); } }`, root);
            object.hit = () => { root.counts[name]++; };
            object.target = target;
        };
        root.checkAmbientOpacity();
        root.wave.fraction = 0.5;
        root.watchStars();
        make(root.sky, "Drift", "sky");
        make(root.ring, "Rotation", "ring");
        make(root.wave, "Wave", "wave");
    }
    property real maxStar: 0
    property var starItems: []
    function reset() { root.counts = ({ sky: 0, ring: 0, wave: 0 }); }
    function snapshot() { return { sky: root.sky.drift, ring: root.ring.rotation, wave: root.wave.wave }; }

    // Each phase runs one window; `begin` sets it up, `end` records it.
    readonly property var phases: [
        { name: "running", begin: () => {}, },
        { name: "dpms_off", begin: () => { CortetsuHypr.idleDpmsOff = true; } },
        { name: "lit_again", begin: () => { CortetsuHypr.idleDpmsOff = false; } },
        { name: "reduced", begin: () => { CortetsuDesign.reducedMotion = true; } },
        { name: "music", begin: () => { CortetsuDesign.reducedMotion = false; root.hole.playing = true;
              root.turnMark = root.hole.turn ?? 0; root.clockMark = root.hole.clockMs ?? 0; } }
    ]
    property var held: ({})
    property var before: ({})

    Timer {
        id: clock
        interval: WINDOW; repeat: true; running: false
        onTriggered: {
            const phase = root.phases[root.step];
            if (phase.name === "running") root.result.maxStar = root.maxStar;
            const now = root.snapshot();
            root.result[phase.name] = { counts: root.counts, moved: now.sky !== root.before.sky || now.ring !== root.before.ring || now.wave !== root.before.wave };
            if (phase.name === "music")
                root.result.musicRatio = (root.hole.turn - root.turnMark) / Math.max(1, root.hole.clockMs - root.clockMark);
            root.step++;
            if (root.step >= root.phases.length) {
                root.result.layers = { sky: layers(root.sky), plain: layers(plain), grained: layers(grained) };
                console.log("MOTION " + JSON.stringify(root.result));
                Qt.quit();
                return;
            }
            root.reset();
            root.before = root.snapshot();
            root.phases[root.step].begin();
        }
    }
    Timer {
        interval: 200; repeat: true; running: true
        onTriggered: {
            root.waited++;
            if (clock.running) return;
            if (root.locate()) {
                root.wire();
                root.reset();
                root.before = root.snapshot();
                clock.running = true;
            } else if (root.waited > 60) {
                console.log("MOTION_NOT_FOUND " + [!!root.sky, !!root.hole, !!root.ring, !!root.wave]);
                Qt.quit();
            }
        }
    }
    Timer { interval: 30000; running: true; onTriggered: { console.log("MOTION_TIMEOUT"); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-lock-motion-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL.replace("WINDOW", str(WINDOW_MS)))
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    found = re.search(r"MOTION (\{.*\})", output)
    assert found, output
    data = json.loads(found.group(1))
    seconds = WINDOW_MS / 1000
    rates = {name: {k: round(v / seconds) for k, v in phase["counts"].items()} for name, phase in data.items() if isinstance(phase, dict) and "counts" in phase}
    print(f"changes per second by phase: {rates}; music ratio {data.get('musicRatio')}; layers {data['layers']}")
    for marker in ("TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output
    for what in ("sky", "ring", "wave"):
        # 20 Hz is 40 changes in a window; the floor leaves room for a loaded machine.
        assert 15 <= data["running"]["counts"][what] <= 50, f"{what} follows the 20 Hz clock, saw {rates['running'][what]} Hz"
        for phase in ("dpms_off", "reduced"):
            assert data[phase]["counts"][what] == 0, f"{what} stands still in {phase}"
    for phase in ("dpms_off", "reduced"):
        assert not data[phase]["moved"], f"nothing moved in {phase}"
    assert data["maxStar"] > 0.5, f"stars still twinkle (max opacity {data['maxStar']})"
    assert data["opacity"] == 1 and data["dimmed"] == 0.3, f"the clock's id leaves LockCard.ambient alone: secondaryOpacity {data['opacity']}, dimmed {data['dimmed']}"
    assert data["lit_again"]["moved"], "the motion resumes when the outputs are back"
    assert 2.5 <= (data.get("musicRatio") or 0) <= 3.5, f"music turns the rings three times as fast, saw {data.get('musicRatio')}"
    assert data["layers"]["sky"] == 0 and data["layers"]["plain"] == 0, f"a panel without grain holds no grain layer: {data['layers']}"
    assert data["layers"]["grained"] >= 1, f"a panel with grain still builds it: {data['layers']}"

print("PASS: the sky, the rings and the usage waves share one 20 Hz clock, stop with the outputs off or reduced motion, resume, and turn three times as fast with music")
