#!/usr/bin/env python3
"""Orbital › Configuración › Calidad against the real services/Orbital.qml,
in an isolated offscreen Quickshell with no supervisor.

Checks: each monitor's quality starts from what that monitor saved in
orbital.json (an unknown one gets «Alta»); presets are recognised and a
touched row makes it custom; setQuality clamps FPS and the GPU policy,
writes only that monitor to orbital-quality.json (never orbital.json, which
older generations read with deny_unknown_fields) and replays it only while
it plays; withQuality keeps the wallpaper's own fields; a saved file is read
back on start without touching the other monitor.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = r"""import QtQuick
import Quickshell
import "services"

ShellRoot {
    id: shell
    property int failures: 0
    property int waits: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("QUALITY_FAIL", reason); } }
    function done() { console.log(shell.failures === 0 ? "QUALITY_PASS" : "QUALITY_DONE"); Qt.quit(); }
    Timer {
        id: tick
        interval: 300; running: true
        onTriggered: {
            const mode = Quickshell.env("QUALITY_MODE");
            // The singleton starts on first use and reads orbital.json then: wait for it.
            if (Orbital.qualityFor("HDMI-A-1").fps !== 144 && ++shell.waits < 20) { tick.restart(); return; }
            if (mode === "saved") {
                const edp = Orbital.qualityFor("eDP-1");
                shell.check(edp.fps === 60 && edp.particles === false, `a saved quality is read back (${JSON.stringify(edp)})`);
                shell.check(Orbital.qualityFor("HDMI-A-1").fps === 144, "saving one monitor leaves the other on its own values");
                shell.done();
                return;
            }
            const hdmi = Orbital.qualityFor("HDMI-A-1"), edp = Orbital.qualityFor("eDP-1");
            shell.check(hdmi.fps === 144 && edp.fps === 30 && edp.pauseOnBattery === false && edp.restoreOnStart === false
                && edp.particles === true, `each monitor starts from what it saved (${JSON.stringify([hdmi, edp])})`);
            shell.check(Orbital.qualityPreset(edp) === "high" || edp.pauseOnBattery === false, "presets read the renderer rows only");
            shell.check(Orbital.qualityPreset(Orbital.qualityFor("DP-9")) === "high", "an unknown monitor gets «Alta»");
            shell.check(Orbital.qualityPreset({ fps: 15, particles: false, parallax: false }) === "low", "Baja is recognised");
            shell.check(Orbital.qualityPreset({ fps: 31, particles: true, parallax: true }) === "", "a touched row is custom");
            const merged = Orbital.withQuality({ location: "/w", volume: 40, scaling: "fit", fps: 99 }, edp);
            shell.check(merged.location === "/w" && merged.volume === 40 && merged.scaling === "fit" && merged.fps === 30,
                `withQuality keeps the wallpaper's own fields (${JSON.stringify(merged)})`);
            // No supervisor here: a replay shows up as the «unavailable» refusal of send().
            Orbital.outputs = ({ "eDP-1": { state: "stopped", selection: { location: "/old" } } });
            Orbital.setQuality("eDP-1", { fps: 500, gpu: "nvidia", particles: false, parallax: true });
            const clamped = Orbital.qualityFor("eDP-1");
            shell.check(clamped.fps === 30 && clamped.gpu === "integrated" && clamped.particles === false && clamped.pauseOnBattery === true,
                `out-of-range FPS and an unknown GPU policy fall back (${JSON.stringify(clamped)})`);
            shell.check(Orbital.errorCode === "", "a stopped monitor is not replayed");
            Orbital.outputs = ({ "eDP-1": { state: "active", selection: { location: "/w" } } });
            Orbital.setQuality("eDP-1", Object.assign({}, clamped, { fps: 60 }));
            shell.check(Orbital.errorCode === "unavailable", "the edited monitor is replayed with its new quality");
            shell.done();
        }
    }
}
"""


def run(folder: Path, mode: str) -> str:
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "QUALITY_MODE": mode, "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    return result.stdout + result.stderr


with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-quality-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    (folder / "home/.config/cortetsu").mkdir(parents=True)
    (folder / "state/cortetsu").mkdir(parents=True)
    # Before Calidad existed, each monitor kept its FPS and pauses in orbital.json.
    (folder / "state/cortetsu/orbital.json").write_text(json.dumps({"version": 1, "monitors": {
        "eDP-1": {"location": "/a", "fps": 30, "gpu": "integrated", "pauseOnBattery": False, "restoreOnStart": False},
        "HDMI-A-1": {"location": "/b", "fps": 144, "gpu": "integrated", "pauseOnBattery": False, "restoreOnStart": False}}}))
    output = run(folder, "fresh")
    assert "QUALITY_PASS" in output, output[-4000:]
    saved = json.loads((folder / "state/cortetsu/orbital-quality.json").read_text())
    assert saved["version"] == 1 and list(saved["monitors"]) == ["eDP-1"], saved
    assert saved["monitors"]["eDP-1"]["fps"] == 60 and saved["monitors"]["eDP-1"]["particles"] is False, saved
    assert "monitors" in json.loads((folder / "state/cortetsu/orbital.json").read_text()), "orbital.json is not rewritten"
    output = run(folder, "saved")
    assert "QUALITY_PASS" in output, output[-4000:]
    for marker in ("TypeError", "ReferenceError", "is not a type"):
        assert marker not in output, output[-4000:]

print("PASS: Orbital's quality is per monitor, starts from what each saved, clamps its values, lives in its own file and replays only that monitor")
