#!/usr/bin/env python3
"""Runs fixture_WallpaperDim.qml under Quickshell in a private HOME.

The real WallpaperDimLayer (the host Background.qml uses) and WallpaperDim:
no layer at 0 %, clamped to 80 %, no input, instant under reduced motion and
unloaded once the fade to 0 ends. Nothing reads or writes the user's files or
the compositor (offscreen platform).
"""
from __future__ import annotations

from pathlib import Path
import re
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[2]
FIXTURE = REPO / "cortetsu/tests/qml/wallpaper/fixture_WallpaperDim.qml"
RUNTIME_FILES = (
    "modules/background/WallpaperDim.qml",
    "modules/background/WallpaperDimLayer.qml",
    *(f"theme/{path.name}" for path in sorted((REPO / "cortetsu/theme").iterdir()) if path.is_file()),
)


def static_contracts() -> None:
    background = (REPO / "cortetsu/modules/background/Background.qml").read_text()
    assert "percent: CortetsuConfig.wallpaperDim" in background and "available: wallpaper.active" in background
    assert "WallpaperDimLayer {" in background
    # Inside the background window, under the widgets: the lock and every other
    # surface are untouched.
    assert background.index('objectName: "wallpaperDim"') < background.index("DesktopWidgetLayer")
    config = (REPO / "cortetsu/modules/CortetsuConfig.qml").read_text()
    assert "Math.max(0, Math.min(80, Math.round(data.wallpaperDim)))" in config
    assert re.search(r"wallpaperDirectory, wallpaperEnabled, wallpaperDim,", config)
    service = (REPO / "cortetsu/modules/CortetsuWallpapers.qml").read_text()
    assert "function dim(percent: int)" in service and "function dimStep()" in service


def main() -> int:
    static_contracts()
    with tempfile.TemporaryDirectory(prefix="wdim") as tmp:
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
        assert "WALLPAPER_DIM_PASS" in result.stdout, "fixture failed"
        warnings = [line for line in result.stdout.splitlines() if (" WARN" in line or "ERROR" in line)
                    and "WAYLAND_DISPLAY" not in line and "QT_QPA_PLATFORM" not in line and "--- WARNING ---" not in line]
        assert not warnings, warnings
    print("PASS: the dim layer does not exist at 0 %, clamps to 80 %, takes no input, follows reduced motion and unloads after its fade")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
