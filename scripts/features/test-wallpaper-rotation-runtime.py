#!/usr/bin/env python3
"""Runs fixture_WallpaperRotation.qml under Quickshell in a private HOME.

The real WallpaperRotation (clock, 30 ms ticker, state file) drives a double of
the wallpaper applier with an injected clock and random source. Nothing reads or writes the user's files
or the compositor (offscreen platform): HOME and every XDG root are temporary.
Also checks, in the sources, that the rotation reuses the manual apply path.
"""
from __future__ import annotations

from pathlib import Path
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[2]
FIXTURE = REPO / "cortetsu/tests/qml/wallpaper/fixture_WallpaperRotation.qml"
RUNTIME_FILES = (
    "modules/wallpaper/WallpaperRotation.qml",
    "modules/wallpaper/WallpaperRotation.js",
)


def static_contracts() -> None:
    service = (REPO / "cortetsu/modules/CortetsuWallpapers.qml").read_text()
    # Rotation goes through the manual apply path, with the palette it brings.
    assert "applier: root" in service and "function apply(path: string): bool" in service
    for context in ("Orbital.locked", "GameMode.enabled", "CortetsuHypr.focusedFullscreen", "Orbital.anyRunning"):
        assert context in service, context
    config = (REPO / "cortetsu/modules/CortetsuConfig.qml").read_text()
    assert '["off", "15m", "30m", "1h", "3h", "1d"].includes(data.wallpaperRotation)' in config
    assert "wallpaperRotation, transparencyEnabled" in config


def main() -> int:
    static_contracts()
    with tempfile.TemporaryDirectory(prefix="wrot") as tmp:
        home = Path(tmp)
        for directory in ("state", "cache", "config", "run"):
            (home / directory).mkdir()
        (home / "run").chmod(0o700)
        env = {
            "PATH": "/usr/bin:/bin", "HOME": str(home), "XDG_STATE_HOME": str(home / "state"),
            "XDG_CACHE_HOME": str(home / "cache"), "XDG_CONFIG_HOME": str(home / "config"),
            "XDG_RUNTIME_DIR": str(home / "run"), "QT_QPA_PLATFORM": "offscreen",
            "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "LANG": "C.UTF-8",
        }
        runtime = home / "runtime"
        for relative in RUNTIME_FILES:
            (runtime / relative).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / "cortetsu" / relative, runtime / relative)
        shutil.copyfile(FIXTURE, runtime / "shell.qml")
        try:
            result = subprocess.run(["qs", "-p", str(runtime), "--no-color"], env=env, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=90)
        except subprocess.TimeoutExpired as error:
            raise AssertionError(f"fixture did not exit within 90 seconds\n{error.stdout}") from error
        print(result.stdout)
        assert "WALLPAPER_ROTATION_PASS" in result.stdout, "fixture failed"
        warnings = [line for line in result.stdout.splitlines() if " WARN" in line or "ERROR" in line]
        assert not warnings, warnings
        assert not (home / ".local").exists(), "the test wrote outside its state directory"
    print("PASS: the rotation keeps its clock and round on disk, waits for lock, game, fullscreen and animated wallpapers")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
