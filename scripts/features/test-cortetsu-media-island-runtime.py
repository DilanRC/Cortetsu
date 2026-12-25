#!/usr/bin/env python3
"""The Hub's media island and the shapes of sound, on the offscreen platform.

- with nothing playing the island takes no room and holds no analyser: the Hub
  is laid out as if it did not exist;
- with a track it sits beside Núcleo, inside the edge on every side of the
  screen, and only a playing track runs cava;
- a click plays or pauses, the right button opens the player, the wheel moves
  one track per gesture, a new track widens the island and it settles back;
- every shape draws what the analyser gives, stays inside its box, and a
  hidden one stops reading.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")

SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules"
import "services"
import "services/SpectrumForms.js" as Forms
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property var mark: null
    property var seen: []
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property var colours: CortetsuColours
    readonly property var song: ({ title: "Kaze no Uta", artist: "Hana", art: "", playing: true })
    function verify(value, reason) { if (!value) console.log("MEDIA_FAIL", reason); else checks++; }
    property bool pending: false
    function shoot(item, name) {
        if (!renderDir) return;
        pending = true;
        item.grabToImage(r => { r.saveToFile(`${renderDir}/${name}.png`); root.pending = false; });
    }

    Window {
        id: window
        width: 1280; height: 900; visible: true; color: "#20242c"
        CortetsuBottomHubView {
            id: view
            y: 8
            width: 1280
            height: thickness
            anchor: "bottom-center"
            launcherActive: false
            workspaceCount: 3; workspaceDisplayType: 0; workspaceShowAppIcons: false; workspaceMonochromeIcons: false
            workspaceAppIconSources: ({}); workspaceOffset: 0; activeWsId: 1; occupiedWorkspaceIds: []
            dockItems: [{ key: "files", title: "Files", active: false, pinned: true, running: true, windowCount: 2, iconSource: "" }]
            trayItems: []
            modeVisible: true; appsVisible: true; trayVisible: true; statusVisible: true
            volumeIcon: "volume_up"; volumeMuted: false; networkIcon: "wifi"; networkTooltip: "Red"; networkActive: true
            bluetoothIcon: "bluetooth"; bluetoothActive: false; batteryIcon: "battery_full"; batteryCritical: false
            batteryTooltip: "Batería"; audioVisible: true; networkVisible: true; bluetoothVisible: true; batteryVisible: true
            statusPopoutsEnabled: true; notificationCount: 0; sidebarActive: false; recordingActive: false
            dndActive: false; idleInhibited: false; now: new Date(2026, 11, 25, 12, 0); sessionActive: false
            onMediaToggleRequested: root.seen = root.seen.concat(["toggle"])
            onMediaStepRequested: direction => root.seen = root.seen.concat([`step${direction}`])
            onMediaOpenRequested: centerX => root.seen = root.seen.concat([centerX > view.mediaAt && centerX < view.mediaAt + view.mediaLength ? "open" : "open-off-island"])
        }
        Grid {
            y: 120; columns: 3; spacing: 20; padding: 20
            Repeater {
                id: shapes
                model: Forms.forms
                CortetsuSpectrumView {
                    required property string modelData
                    width: 380; height: 340
                    form: modelData
                    active: shapes.live
                }
                property bool live: false
            }
        }
    }
    TestEvent { id: input }

    function press(button) { input.mouseClick(view.islands[4], 20, 20, button, Qt.NoModifier, -1); }
    function wheel(delta) { input.mouseWheel(view.islands[4], 20, 20, Qt.NoButton, Qt.NoModifier, 0, delta, -1); }

    readonly property var steps: [
        () => view.Window.window?.active === true && view.glide,
        () => { const media = view.islands[4];
                verify(!media.visible && view.mediaLength === 0, "nothing playing: no island");
                verify(CortetsuSpectrum.consumers === 0, "nothing playing: nobody holds the analyser");
                root.mark = { mode: view.modeAt, core: view.coreLength };
                verify(view.coreLength === view.islands[0].width, "Núcleo measures as before");
                view.mediaTrack = Object.assign({}, root.song, { playing: false });
                return true; },
        () => { const media = view.islands[4];
                verify(media.visible && media.width > 60, `a paused track shows (${media.width})`);
                verify(CortetsuSpectrum.consumers === 0, "a paused track does not run cava");
                verify(!media.announcing, "a paused track is not announced");
                root.mark = media.width;
                view.mediaTrack = root.song;
                return true; },
        () => CortetsuSpectrum.available,
        () => { verify(CortetsuSpectrum.consumers === 1, `one holder (${CortetsuSpectrum.consumers})`);
                view.mediaLively = false;
                verify(CortetsuSpectrum.consumers === 0, "power saver or a hidden Hub lets go of cava");
                view.mediaLively = true;
                view.mediaTrack = Object.assign({}, root.song, { title: "Una canción con un nombre bastante más largo que la isla" });
                const media = view.islands[4];
                verify(media.announcing, "a new track is announced");
                verify(media.wordsWidth > media.textRoom && media.wordsWidth <= media.textRoom * 1.6, `wider while announced (${media.wordsWidth})`);
                return true; },
        () => view.islands[4].x === view.mediaAt,
        () => { shoot(view, "hub-media"); return true; },
        () => !root.pending,
        () => { press(Qt.LeftButton); press(Qt.RightButton);
                verify(String(root.seen) === "toggle,open", `click and right click (${root.seen})`);
                root.seen = [];
                wheel(-40); wheel(-40);
                verify(root.seen.length === 0, "a touchpad's first deltas change nothing");
                wheel(-40); wheel(-120); wheel(-120);
                verify(String(root.seen) === "step1", `one track per gesture (${root.seen})`);
                root.seen = [];
                CortetsuDesign.reducedMotion = true;
                for (const anchor of ["bottom-center", "bottom-left", "bottom-right", "middle-left", "middle-right"]) {
                    view.anchor = anchor;
                    const lateral = anchor.startsWith("middle");
                    view.width = lateral ? view.thickness : 1280;
                    view.height = lateral ? 860 : view.thickness;
                    const [mode, apps, , , media] = view.islands;
                    const at = item => lateral ? item.y : item.x;
                    const size = item => lateral ? item.height : item.width;
                    verify(Math.abs(at(media) - (at(mode) + size(mode) + view.pairGap)) < 0.5, `${anchor}: beside Núcleo (${at(media)})`);
                    verify(at(media) + size(media) + view.gap - 0.5 <= at(apps), `${anchor}: clear of Aplicaciones`);
                    verify((lateral ? media.width : media.height) === (lateral ? mode.width : mode.height), `${anchor}: as thick as its neighbour`);
                }
                view.anchor = "bottom-center"; view.width = 1280; view.height = view.thickness;
                view.modeVisible = false;
                verify(view.mediaAt === view.modeAt, "alone in its group when Núcleo is off");
                view.modeVisible = true;
                view.mediaTrack = null;
                verify(view.mediaLength === 0 && CortetsuSpectrum.consumers === 0, "it goes with the music");
                shapes.live = true;
                return true; },
        () => CortetsuSpectrum.available && CortetsuSpectrum.values[0] > 0,
        () => { for (let i = 0; i < shapes.count; i++) {
                    const shape = shapes.itemAt(i);
                    verify(shape.levels.length === shape.count && shape.levels.some(v => v > 0), `${shape.form}: reads the analyser`);
                    const marks = shape.children.filter(c => c.level !== undefined);
                    verify(shape.wave ? marks.length === 0 : marks.length === shape.count, `${shape.form}: one mark per level`);
                    verify(marks.every(m => m.height > 0 && m.height <= shape.height + 0.5 && (shape.ring || (m.x >= -0.5 && m.x + m.width <= shape.width + 0.5))),
                        `${shape.form}: inside its box`);
                }
                shoot(window.contentItem, "forms");
                return true; },
        () => !root.pending,
        () => { shapes.live = false;
                verify(CortetsuSpectrum.consumers === 0, "hidden shapes let go");
                verify(shapes.itemAt(0).levels.every(v => v === 0), "and read nothing");
                // The pure part.
                verify(String(Forms.resample([0, 1, 0, 0.5], 2)) === "1,0.5", "a beat survives resampling");
                verify(String(Forms.resample([], 2)) === "0,0" && Forms.resample([1], 3).length === 3, "any number of samples");
                const mirror = [0, 1, 2, 3, 4].map(i => Forms.sampleFor("mirror", i, 5));
                verify(String(mirror) === "4,2,0,2,4", `bass in the middle (${mirror})`);
                for (const form of Forms.forms) for (const n of [1, 2, 5, 48])
                    verify(Array.from({ length: n }, (_, i) => Forms.sampleFor(form, i, n)).every(s => s >= 0 && s < n), `${form} ${n}: a sample that exists`);
                for (const levels of [[0, 1, 0, 1, 1], [1], [0.4, 0.2], Array(48).fill(1)]) {
                    const line = Forms.wave(levels, 300, 100);
                    verify(line.every(([x, y]) => x >= 0 && x <= 300 && y >= -0.001 && y <= 100) && line.every((p, i) => i === 0 || p[0] >= line[i - 1][0]),
                        `the wave of ${levels.length} levels stays in its box and runs left to right`);
                }
                verify(Forms.valid("wave") && !Forms.valid("lava") && !Forms.valid(undefined), "known forms only");
                return true; }
    ]

    Timer {
        interval: 80; repeat: true; running: true
        onTriggered: {
            if (root.step >= root.steps.length) { console.log(`MEDIA_PASS ${root.checks}`); Qt.quit(); return; }
            if (root.steps[root.step]()) root.step++;
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("MEDIA_FAIL timeout at", root.step); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-media-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    (folder / "bin").mkdir()
    (folder / "run").mkdir(mode=0o700)
    cava = folder / "bin/cava"
    cava.write_text("#!/bin/sh\nline=$(for i in $(seq 60); do printf '%s;' $((100 - i)); done)\n"
                    "while :; do echo \"$line\"; sleep 0.1; done\n")
    cava.chmod(0o755)
    env = {**os.environ, "QT_QPA_PLATFORM": os.environ.get("CORTETSU_TEST_QPA", "offscreen"), "HOME": str(home),
           "PATH": f"{folder / 'bin'}:{os.environ['PATH']}", "QS_DISABLE_CRASH_HANDLER": "1",
           "QSG_RENDER_LOOP": "basic", "XDG_CONFIG_HOME": str(home / ".config"),
           "XDG_CACHE_HOME": str(home / ".cache"), "XDG_STATE_HOME": str(home / ".local/state"),
           "CORTETSU_RENDER_DIR": RENDER_DIR}
    if env["QT_QPA_PLATFORM"] == "offscreen":
        env.pop("WAYLAND_DISPLAY", None)
        env["XDG_RUNTIME_DIR"] = str(folder / "run")
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    assert "MEDIA_PASS" in output, output[-6000:]
    for marker in ("MEDIA_FAIL", "TypeError", "ReferenceError", "Binding loop", "is not a type", "Unable to assign",
                   "more visible items"):
        assert marker not in output, output[-6000:]
    checks = output.split("MEDIA_PASS ")[1].split()[0]

print(f"PASS: the media island and the shapes of sound ({checks} checks)")
