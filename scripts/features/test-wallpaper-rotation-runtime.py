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
import struct
import subprocess
import tempfile
import zlib

REPO = Path(__file__).resolve().parents[2]
FIXTURE = REPO / "cortetsu/tests/qml/wallpaper/fixture_WallpaperRotation.qml"
RUNTIME_FILES = (
    "modules/wallpaper/WallpaperRotation.qml",
    "modules/wallpaper/WallpaperRotation.js",
    "modules/wallpaper/WallpaperLists.js",
)


def _png() -> bytes:
    """A 1x1 RGBA PNG."""
    def chunk(kind: bytes, data: bytes) -> bytes:
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\x00\x00\x00\x00\xff")) + chunk(b"IEND", b""))


PNG = _png()


def select_refuses_empty_files() -> None:
    """The real helper never writes an empty file to path.txt."""
    with tempfile.TemporaryDirectory(prefix="wsel") as tmp:
        state = Path(tmp) / "state"
        env = {"PATH": "/usr/bin:/bin", "HOME": tmp, "XDG_STATE_HOME": str(state)}
        empty = Path(tmp) / "empty.png"
        empty.write_bytes(b"")
        good = Path(tmp) / "good.png"
        good.write_bytes(PNG)
        refused = subprocess.run([str(REPO / "cortetsu/bin/cortetsu-wallpaper-select"), str(empty)], env=env,
                                 capture_output=True, text=True)
        assert refused.returncode != 0 and "empty wallpaper file" in refused.stderr, refused
        assert not (state / "cortetsu/wallpaper/path.txt").exists(), "an empty file reached path.txt"
        accepted = subprocess.run([str(REPO / "cortetsu/bin/cortetsu-wallpaper-select"), str(good)], env=env,
                                  capture_output=True, text=True)
        assert accepted.returncode == 0, accepted
        assert (state / "cortetsu/wallpaper/path.txt").read_text().strip() == str(good.resolve())


def static_contracts() -> None:
    service = (REPO / "cortetsu/modules/CortetsuWallpapers.qml").read_text()
    # Rotation goes through the manual apply path, with the palette it brings.
    assert "applier: root" in service and "function apply(path: string, by = " in service
    for context in ("Orbital.locked", "GameMode.enabled", "CortetsuHypr.anyFullscreen", "Orbital.anyRunning"):
        assert context in service, context
    # Any monitor, not just the focused workspace; no rotation without the wallpaper.
    assert "fullscreen: CortetsuHypr.anyFullscreen" in service and "disabled: !CortetsuConfig.wallpaperEnabled" in service
    assert "anyFullscreen: Fullscreen.hasFullscreen(Hyprland.toplevels.values" in (REPO / "cortetsu/modules/CortetsuHypr.qml").read_text()
    # Paths are compared by their real path when confirming an apply.
    assert "canonical(next) === canonical(pendingApplyPath)" in service
    config = (REPO / "cortetsu/modules/CortetsuConfig.qml").read_text()
    assert '["off", "15m", "30m", "1h", "3h", "1d"].includes(data.wallpaperRotation)' in config
    assert "wallpaperRotation, wallpaperList, wallpaperByScreen: true, transparencyEnabled" in config


def main() -> int:
    static_contracts()
    select_refuses_empty_files()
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
        # Real files: the rotation checks that the image loads before it asks.
        walls = home / "walls"
        for name in ("a.png", "b.png", "c.png", "d.webp", "sub/e.jpg", "clima/lluvia.png"):
            (walls / name).parent.mkdir(parents=True, exist_ok=True)
            (walls / name).write_bytes(PNG)  # Qt decodes by content, not by extension
        (walls / "notes.txt").write_text("not an image")
        (walls / "zbad.png").write_bytes(b"this is not a picture")
        (walls / "zempty.png").write_bytes(b"")
        env["WALLS_DIR"] = str(walls)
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
        # The two damaged files and the deleted one make the Image probe log why it refused them.
        expected = ("zbad.png", "zempty.png", "borrada.png", "libpng error")
        warnings = [line for line in result.stdout.splitlines()
                    if (" WARN" in line or "ERROR" in line) and not any(name in line for name in expected)]
        assert not warnings, warnings
        assert not (home / ".local").exists(), "the test wrote outside its state directory"
    print("PASS: the rotation keeps its clock and round on disk, waits for lock, game, fullscreen and animated wallpapers")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
