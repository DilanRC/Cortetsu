#!/usr/bin/env python3
"""Orbital › Configuración › Calidad against the real services/Orbital.qml,
in an isolated offscreen Quickshell with no supervisor.

Checks: the defaults are the «Alta» preset; presets are recognised and a
touched row makes the quality custom; setQuality clamps FPS and the GPU
policy, writes orbital-quality.json (never orbital.json, which older
generations read with deny_unknown_fields) and replays only monitors that
play a wallpaper; without its file it starts from the monitors saved
before the quality was global; withQuality puts the global fields over a selection
without touching its own; a saved file is read back on start.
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
    Timer {
        interval: 300; running: true
        onTriggered: {
            const mode = Quickshell.env("QUALITY_MODE");
            // The singleton starts on first use and reads orbital.json then: wait for it.
            if (mode === "seeded" && Orbital.quality.fps !== 144 && ++shell.waits < 20) { restart(); return; }
            if (mode === "seeded") {
                shell.check(Orbital.quality.fps === 144 && Orbital.quality.pauseOnBattery === false
                    && Orbital.quality.restoreOnStart === false && Orbital.quality.particles === true,
                    `without its file the quality starts from the saved monitors (${JSON.stringify(Orbital.quality)})`);
                console.log(shell.failures === 0 ? "QUALITY_PASS" : "QUALITY_DONE");
                Qt.quit();
                return;
            }
            if (mode === "saved") {
                shell.check(Orbital.quality.fps === 60 && Orbital.quality.particles === false, `a saved quality is read back (${JSON.stringify(Orbital.quality)})`);
                console.log(shell.failures === 0 ? "QUALITY_PASS" : "QUALITY_DONE");
                Qt.quit();
                return;
            }
            shell.check(Orbital.qualityPreset(Orbital.quality) === "high", "defaults are the «Alta» preset");
            shell.check(Orbital.qualityPreset({ fps: 15, particles: false, parallax: false }) === "low", "Baja is recognised");
            shell.check(Orbital.qualityPreset({ fps: 31, particles: true, parallax: true }) === "", "a touched row is custom");
            const merged = Orbital.withQuality({ location: "/w", volume: 40, scaling: "fit", fps: 99 });
            shell.check(merged.location === "/w" && merged.volume === 40 && merged.scaling === "fit" && merged.fps === 30
                && merged.particles === true && merged.pauseOnBattery === true, `withQuality keeps the wallpaper's own fields (${JSON.stringify(merged)})`);
            // No supervisor here: a replay shows up as the «unavailable» refusal of send().
            Orbital.outputs = ({ "DP-1": { state: "stopped", selection: { location: "/old" } } });
            Orbital.setQuality({ fps: 500, gpu: "nvidia", particles: false, parallax: true, pauseOnBattery: false, pauseFullscreen: true, restoreOnStart: true });
            shell.check(Orbital.quality.fps === 30 && Orbital.quality.gpu === "integrated" && Orbital.quality.particles === false,
                `out-of-range FPS and an unknown GPU policy fall back (${JSON.stringify(Orbital.quality)})`);
            shell.check(Orbital.errorCode === "", "a stopped monitor is not replayed");
            Orbital.outputs = ({ "DP-1": { state: "active", selection: { location: "/w" } } });
            Orbital.setQuality(Object.assign({}, Orbital.quality, { fps: 60 }));
            shell.check(Orbital.errorCode === "unavailable", "a playing monitor is replayed with the new quality");
            console.log(shell.failures === 0 ? "QUALITY_PASS" : "QUALITY_DONE");
            Qt.quit();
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
    # Before the quality was global, each monitor kept its own FPS and pauses.
    (folder / "state/cortetsu/orbital.json").write_text(json.dumps({"version": 1, "monitors": {
        "eDP-1": {"location": "/a", "fps": 30, "gpu": "integrated", "pauseOnBattery": False, "restoreOnStart": False},
        "HDMI-A-1": {"location": "/b", "fps": 144, "gpu": "integrated", "pauseOnBattery": False, "restoreOnStart": False}}}))
    output = run(folder, "seeded")
    assert "QUALITY_PASS" in output, output[-4000:]
    (folder / "state/cortetsu/orbital.json").unlink()
    output = run(folder, "fresh")
    assert "QUALITY_PASS" in output, output[-4000:]
    saved = json.loads((folder / "state/cortetsu/orbital-quality.json").read_text())
    assert saved["fps"] == 60 and saved["particles"] is False and saved["version"] == 1, saved
    assert not (folder / "state/cortetsu/orbital.json").exists(), "the quality must not touch orbital.json"
    output = run(folder, "saved")
    assert "QUALITY_PASS" in output, output[-4000:]
    for marker in ("TypeError", "ReferenceError", "is not a type"):
        assert marker not in output, output[-4000:]

print("PASS: Orbital's global quality has presets, clamps its values, lives in its own file and replays only playing monitors")
