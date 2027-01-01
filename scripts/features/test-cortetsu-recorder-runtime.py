#!/usr/bin/env python3
"""The shell knows what is being recorded, whoever started it.

The real CortetsuRecorder and the real `cortetsu-record` run against a stand-in
recorder: from the button, from outside (a shortcut) and when it ends on its own.
Nothing records a screen.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
NATIVE = Path(os.environ.get("CORTETSU_NATIVE_BIN_DIR", REPO / "dist/native"))

SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"

ShellRoot {
    id: root
    property int step: 0
    property int waited: 0
    property bool sawBusy: false
    readonly property var steps: [
        ["the state file exists before any recording", () => !CortetsuRecorder.running && !CortetsuRecorder.busy, () => {
            CortetsuRecorder.start(); root.sawBusy = CortetsuRecorder.busy; CortetsuRecorder.start(); }],
        ["the button says at once that it is on its way", () => root.sawBusy, () => {}],
        ["it records", () => CortetsuRecorder.running && !CortetsuRecorder.busy && CortetsuRecorder.elapsed > 0, () => CortetsuRecorder.stop()],
        ["it stops", () => !CortetsuRecorder.running && !CortetsuRecorder.busy, () => Quickshell.execDetached(["cortetsu-record", "toggle"])],
        ["a recording started elsewhere shows", () => CortetsuRecorder.running && CortetsuRecorder.elapsed > 1, () => Quickshell.execDetached(["cortetsu-record", "toggle"])],
        ["and so does its end", () => !CortetsuRecorder.running, () => CortetsuRecorder.start()],
        ["a third one runs", () => CortetsuRecorder.running && !CortetsuRecorder.busy, () => Quickshell.execDetached(["sh", "-c", "kill -9 $(cat $HOME/recorder.pid)"])],
        ["one that dies on its own is noticed", () => !CortetsuRecorder.running && !CortetsuRecorder.busy, () => CortetsuRecorder.start()],
        // What it records is taken from it, and it goes on alive with nothing to
        // write: the button and the shortcut stop it at the same time.
        ["a fourth one runs", () => CortetsuRecorder.running && !CortetsuRecorder.busy, () => {
            Quickshell.execDetached(["sh", "-c", ": > $HOME/withdrawn"]); CortetsuRecorder.stop(); Quickshell.execDetached(["cortetsu-record", "stop"]); }],
        ["it ends once", () => !CortetsuRecorder.running && !CortetsuRecorder.busy, () => Quickshell.execDetached(["sh", "-c", "sleep 0.5; : > $HOME/settled"])],
        ["and stays ended", () => settled.loaded && !CortetsuRecorder.running, () => {}]
    ]
    FileView { id: settled; path: Quickshell.env("HOME") + "/settled"; printErrors: false }
    Timer { interval: 100; repeat: true; running: !settled.loaded; onTriggered: settled.reload() }
    Timer {
        interval: 25; repeat: true; running: true
        onTriggered: {
            const [name, ready, next] = root.steps[root.step];
            if (!ready()) {
                if (++root.waited > 240) { console.log("RECORDER_FAIL", name); Qt.quit(); }
                return;
            }
            console.log("RECORDER_OK", name);
            root.waited = 0;
            if (++root.step === root.steps.length) { console.log("RECORDER_RUNTIME_PASS", root.step); Qt.quit(); return; }
            next();
        }
    }
}
"""

RECORDER = """#!/bin/sh
[ "$1" = --list-monitors ] && { sleep 0.2; echo 'eDP-1|1920x1080'; exit 0; }
echo $$ > "$HOME/recorder.pid"; echo run >> "$HOME/runs"
while [ "$#" -gt 0 ]; do [ "$1" = -o ] && { printf video > "$2"; break; }; shift; done
trap 'exit 0' INT TERM
while :; do sleep 0.05; done
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-recorder-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "utils", "bin", "home", "state", "config/cortetsu", "runtime"):
        (folder / name).mkdir(parents=True)
    (folder / "runtime").chmod(0o700)
    shutil.copy(ROOT / "modules/CortetsuRecorder.qml", folder / "modules")
    (folder / "modules/CortetsuConfig.qml").write_text(
        'pragma Singleton\nimport Quickshell\nSingleton { property string screenRecordSavePath: "" }\n')
    (folder / "utils/Paths.qml").write_text(
        'pragma Singleton\nimport Quickshell\nSingleton { readonly property string state: Quickshell.env("XDG_STATE_HOME") + "/cortetsu" }\n')
    (folder / "shell.qml").write_text(SHELL)
    for name, body in {
        "gpu-screen-recorder": RECORDER,
        "notify-send": '#!/bin/sh\nfor word; do :; done; printf "%s\\n" "$*" >> "$HOME/notices"; echo 42\n',
        "hyprctl": "#!/bin/sh\necho '[{\"name\":\"eDP-1\",\"focused\":true,\"refreshRate\":60}]'\n",
        "cortetsu-record": f'#!/bin/sh\nexec "{NATIVE}/cortetsu-desktop-runtime" cortetsu-record "$@"\n',
    }.items():
        (folder / "bin" / name).write_text(body)
        (folder / "bin" / name).chmod(0o755)
    env = {**os.environ, "PATH": f"{folder}/bin:/usr/bin", "HOME": str(folder / "home"),
           "XDG_STATE_HOME": str(folder / "state"), "XDG_CONFIG_HOME": str(folder / "config"),
           "XDG_RUNTIME_DIR": str(folder / "runtime"), "CORTETSU_RECORDINGS_DIR": str(folder / "saved"),
           "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml"), "--no-color"],
                            env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    notices = (folder / "home/notices").read_text().splitlines()
    runs = (folder / "home/runs").read_text().count("run") if (folder / "home/runs").exists() else 0
    saved = len(list((folder / "saved").glob("*.mp4"))) if (folder / "saved").exists() else 0
if "RECORDER_RUNTIME_PASS" not in output:
    raise SystemExit(output)
assert "RECORDER_FAIL" not in output, output
assert runs == 4, f"one recorder per recording, not {runs}"
assert saved == 4, f"{saved} files kept"
ends = [line for line in notices if "terminada" in line or "terminó sola" in line or "incompleta" in line or "No se pudo" in line]
assert len(ends) == 4, f"one notice for each end: {ends}"
print("PASS: the shell follows a recording from the button, from outside and when it dies")
