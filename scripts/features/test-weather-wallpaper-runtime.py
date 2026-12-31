#!/usr/bin/env python3
"""The weather's wallpaper on the real CortetsuWallpapers, in Quickshell (offscreen).

A selector that fails is asked once per sky and not again until the sky or the
library changes. One that works sets it. And a wallpaper put from the command
line is a person's: the next sky leaves it. The selector is a double; colours,
preferences and state live in a temporary tree.
"""
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SINGLETON = "pragma Singleton\nimport QtQuick\nQtObject {\n"
STUBS = {
    "services/Orbital.qml": SINGLETON + "    property bool locked: false\n    property bool anyRunning: false\n}\n",
    "services/GameMode.qml": SINGLETON + "    property bool enabled: false\n}\n",
    "services/Weather.qml": SINGLETON + "    property var cc: ({ weatherCode: 0, isDay: 1 })\n}\n",
    "services/CortetsuColours.qml": SINGLETON + "    function load(data, isPreview) {}\n    function clearPreview(): void {}\n}\n",
    "modules/CortetsuHypr.qml": SINGLETON + "    property bool anyFullscreen: false\n}\n",
    "modules/CortetsuConfig.qml": SINGLETON + """    property string wallpaperDirectory: "/nonexistent"
    property bool smartScheme: false
    property bool useFuzzyWallpapers: false
    property bool wallpaperEnabled: true
    property int wallpaperDim: 0
    property string wallpaperRotation: "off"
    property string wallpaperList: ""
    function integrationEnabled(id: string): bool { return true; }
}
""",
}
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    Loader { active: CortetsuWallpapers.list.length > 0; source: "services/integrations/WeatherWallpaper.qml" }
    IpcHandler {
        target: "sky"
        function set(code: int): void { Weather.cc = { weatherCode: code, isDay: 1 }; }
        function forget(): void { CortetsuWallpapers.forgetChoice(); }
        function choose(path: string): bool { return CortetsuWallpapers.apply(path); }
        function state(): string { return JSON.stringify([CortetsuWallpapers.actualCurrent.split("/").pop(), CortetsuWallpapers.choice.by, CortetsuWallpapers.choice.sky]); }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="ct-sky-") as temporary:
    base = Path(temporary)
    walls, tree, tools, state = base / "walls", base / "tree", base / "bin", base / "state"
    current = state / "cortetsu/wallpaper/path.txt"
    for folder in (walls / "clima/despejado", walls / "clima/lluvia", tools, current.parent, base / "run"):
        folder.mkdir(parents=True)
    (base / "run").chmod(0o700)
    for name in ("mine.png", "terminal.png", "clima/despejado/sun.png", "clima/lluvia/rain.png"):
        (walls / name).write_bytes(b"")
    current.write_text(str(walls / "mine.png"))
    for name in ("modules/CortetsuWallpapers.qml", "modules/CortetsuWallpaperSearch.js", "modules/wallpaper/WallpaperRotation.qml",
                 "modules/wallpaper/WallpaperRotation.js", "modules/wallpaper/WallpaperLists.js",
                 "services/integrations/WeatherWallpaper.qml", "services/WeatherWallpaperRule.js"):
        (tree / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / name, tree / name)
    shutil.copytree(ROOT / "theme", tree / "theme")
    (tree / "assets").mkdir()
    for name, text in STUBS.items():
        (tree / name).write_text(text)
    (tree / "shell.qml").write_text(SHELL)
    selector = tools / "cortetsu-wallpaper-select"

    def selects(works, slow=""):
        body = slow + f'printf %s "$1" > "{current}.new" && mv "{current}.new" "{current}"' if works else "echo no >&2; exit 1"
        (tools / "next").write_text(f'#!/bin/sh\necho "$1" >> "{base}/calls"\n{body}\n')
        (tools / "next").chmod(0o755)
        (tools / "next").rename(selector)

    selects(False)
    env = {**os.environ, "PATH": f"{tools}:/usr/bin", "QT_QPA_PLATFORM": "offscreen", "XDG_STATE_HOME": str(state), "HOME": str(base),
           "XDG_RUNTIME_DIR": str(base / "run"), "CORTETSU_WALLPAPERS_DIR": str(walls), "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    log = base / "qs.log"
    shell = subprocess.Popen(["quickshell", "-p", str(tree / "shell.qml"), "--no-color"], env=env, stdout=log.open("w"), stderr=subprocess.STDOUT)

    def ipc(*args):
        return subprocess.run(["quickshell", "ipc", "-p", str(tree / "shell.qml"), "call", "sky", *args], env=env, text=True,
                              capture_output=True, timeout=10).stdout.strip()

    def calls():
        path = base / "calls"
        return [Path(line).name for line in path.read_text().splitlines()] if path.exists() else []

    def until(check, what):
        end = time.monotonic() + 10
        while not check():
            assert time.monotonic() < end, f"{what}: {calls()} {ipc('state')}\n{log.read_text()[-3000:]}"
            time.sleep(0.1)

    try:
        until(calls, "the first sky")
        time.sleep(2.5)
        assert calls() == ["sun.png"], f"one that fails is asked once: {len(calls())} times"
        selects(True)
        ipc("set", "61")
        until(lambda: json.loads(ipc("state")) == ["rain.png", "weather", "lluvia:1"], "another sky")
        assert calls() == ["sun.png", "rain.png"], calls()
        # From the command line: a person's from then on.
        subprocess.run([str(selector), str(walls / "terminal.png")], check=True)
        until(lambda: json.loads(ipc("state")) == ["terminal.png", "person", "lluvia:1"], "the command line")
        ipc("set", "0")
        until(lambda: json.loads(ipc("state"))[2] == "despejado:1", "the next sky is seen")
        time.sleep(0.5)
        assert json.loads(ipc("state"))[0] == "terminal.png" and len(calls()) == 3, calls()
        # Chosen by hand while the weather is putting its own: the person's wins.
        ipc("forget")
        selects(True, slow='[ "${1##*/}" = rain.png ] && sleep 0.8\n')
        ipc("set", "61")
        until(lambda: calls()[-1] == "rain.png", "the weather starts")
        assert ipc("choose", str(walls / "mine.png")) == "true", "it is taken"
        until(lambda: json.loads(ipc("state"))[:2] == ["mine.png", "person"], "the person's stays")
        time.sleep(0.5)
        assert json.loads(ipc("state"))[0] == "mine.png" and calls()[-2:] == ["rain.png", "mine.png"], calls()
        text = log.read_text()
        for bad in ("TypeError", "ReferenceError", "Binding loop", "is not a type"):
            assert bad not in text, text[-3000:]
    finally:
        shell.kill()
        shell.wait()

print("PASS: the weather asks once per sky and leaves what a person put, also from the command line")
