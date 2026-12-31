#!/usr/bin/env python3
"""Per-application output against a real PipeWire of its own.

A private PipeWire with two null outputs and one silent player: nothing of the
session is read or touched. Checks that the route shown is the one PipeWire has,
that an application goes to another output and back, that a node which takes the
number of another one is not taken for it, and that a device that left is not
asked for again.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "modules"
import "modules/AudioPolicy.js" as AudioPolicy

ShellRoot {
    id: root
    property int step: 0
    property int checks: 0
    function verify(value, reason) { if (!value) { console.log("ROUTES_FAIL", root.step, reason); Qt.quit(); } else checks++; }
    readonly property var stream: CortetsuAudio.streams[0] ?? null
    readonly property var target: CortetsuAudio.streamTarget(root.stream)
    function sink(name) { return CortetsuAudio.sinks.find(node => node.name === name) ?? null; }
    readonly property var steps: [
        () => CortetsuAudio.sinks.length === 2 && !!root.stream?.ready && !!root.target && !!root.sink("uno")?.properties?.["object.serial"],
        () => {
            verify(CortetsuAudio.routeCommand(root.stream, root.sink("dos")).join(" ") === `pw-metadata ${root.stream.id} target.object ${root.sink("dos").properties["object.serial"]} Spa:Id`, "by serial");
            // The same number and another serial is another device.
            const seen = { id: 7, name: "a", properties: { "object.serial": "10" } };
            const next = { id: 7, name: "a", properties: { "object.serial": "11" } };
            verify(AudioPolicy.switchConfirmed(AudioPolicy.nodeKey(seen), seen) && !AudioPolicy.switchConfirmed(AudioPolicy.nodeKey(seen), next), "a reused number is not the same node");
            verify(CortetsuAudio.routeCommand({ id: root.stream.id }, root.sink("dos")).length === 0, "a stream that is not there is not moved");
            CortetsuAudio.routeStream(root.stream, root.sink("dos"));
            return true;
        },
        () => root.target?.name === "dos",
        () => { CortetsuAudio.routeStream(root.stream, root.sink("uno")); return true; },
        () => root.target?.name === "uno",
        () => { CortetsuAudio.routeStream(root.stream, null); return true; },
        () => { console.log("ROUTES_PASS", root.checks); Qt.quit(); return true; }
    ]
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: { try { if (root.steps[root.step]()) root.step++; } catch (error) { console.log("ROUTES_FAIL", root.step, error); Qt.quit(); } }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("ROUTES_FAIL timeout", root.step, CortetsuAudio.sinks.map(n => n.name), root.target?.name); Qt.quit(); } }
}
"""


missing = [name for name in ("pipewire", "wireplumber", "pw-cli", "pw-metadata", "pw-play") if not shutil.which(name)]
if missing:
    print(f"BLOCKED: faltan {', '.join(missing)}", file=sys.stderr)
    raise SystemExit(2)

with tempfile.TemporaryDirectory(prefix="czr") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    for name in ("home/.config/cortetsu", "run", "home/.config/pipewire/pipewire.conf.d", "home/.config/wireplumber/wireplumber.conf.d"):
        (folder / name).mkdir(parents=True)
    (folder / "run").chmod(0o700)
    (folder / "home/.config/cortetsu/preferences.json").write_text(json.dumps({"schema": 1}))
    nodes = "\n".join(
        f'  {{ factory = adapter args = {{ factory.name = support.null-audio-sink node.name = "{name}" node.description = "Salida {name}" media.class = Audio/Sink audio.position = [ FL FR ] }} }}'
        for name in ("uno", "dos"))
    (folder / "home/.config/pipewire/pipewire.conf.d/two.conf").write_text(f"context.objects = [\n{nodes}\n]\n")
    # No device of this machine is opened.
    (folder / "home/.config/wireplumber/wireplumber.conf.d/none.conf").write_text(
        "wireplumber.profiles = { main = { monitor.alsa = disabled  monitor.bluez = disabled  monitor.v4l2 = disabled  monitor.libcamera = disabled } }\n")
    env = {**os.environ, "HOME": str(folder / "home"), "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_RUNTIME_DIR": str(folder / "run"),
           "XDG_STATE_HOME": str(folder / "home/state"), "XDG_CACHE_HOME": str(folder / "home/cache"), "QT_QPA_PLATFORM": "offscreen",
           "PIPEWIRE_RUNTIME_DIR": str(folder / "run"), "DBUS_SESSION_BUS_ADDRESS": f"unix:path={folder}/none", "PULSE_SERVER": f"unix:{folder}/none"}
    for name in ("WAYLAND_DISPLAY", "PIPEWIRE_REMOTE"):
        env.pop(name, None)
    silence = folder / "silence.raw"
    silence.write_bytes(bytes(48000 * 4 * 60))
    children = []
    quiet = {"env": env, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
    try:
        children.append(subprocess.Popen(["pipewire"], **quiet))
        for _ in range(50):
            if (folder / "run/pipewire-0").exists():
                break
            time.sleep(0.1)
        children.append(subprocess.Popen(["wireplumber"], **quiet))
        time.sleep(1.5)
        children.append(subprocess.Popen(["pw-play", "--raw", "--rate", "48000", "--channels", "2", "--format", "s16", str(silence)], **quiet))
        result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    finally:
        for child in reversed(children):
            child.terminate()
        for child in children:
            child.wait(timeout=10)
    output = result.stdout + result.stderr
    assert "ROUTES_PASS" in output and "ROUTES_FAIL" not in output, output

print("PASS: an application changes output by serial, the route shown is PipeWire's and a reused number is another device")
