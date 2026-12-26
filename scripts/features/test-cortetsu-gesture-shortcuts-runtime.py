#!/usr/bin/env python3
"""What the shell does with a gesture, on the offscreen platform.

- each action reaches its owner once: the surface, the window in front, the
  player, the capture, an installed application;
- with the session locked none of them does anything, closing a window above
  all;
- a surface opens by its own shortcut, so its rules are the same as its keys;
- without a window in front Hyprland is not asked;
- each gesture in use has the shortcut hyprland/gestures.lua sends, and it runs
  the action chosen at that moment.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"
import "components/misc"
import "modules/launcher/services"

ShellRoot {
    id: root
    property int checks: 0
    function is(actual, expected, label) {
        if (JSON.stringify(actual) === JSON.stringify(expected)) checks++;
        else console.log("GESTURE_FAIL", label, JSON.stringify(actual), "wanted", JSON.stringify(expected));
    }
    QtObject {
        id: lockDouble
        property QtObject lock: QtObject { property bool locked: false }
        property int asked: 0
        function requestLock() { asked++; }
    }
    GestureShortcuts { id: gestures; lockController: lockDouble }
    Timer {
        // Once the applications have been read.
        readonly property bool ready: !!DesktopEntries.byId("org.demo.Claves") || DesktopEntries.applications.values.length > 0
        interval: 100; running: ready
        onTriggered: {
            const everything = ["window:close", "window:float", "surface:overview", "surface:launcher", "media:next",
                "capture:area", "dnd", "lock", "app:org.demo.Claves"];
            CortetsuHypr.activeToplevel = ({ address: "1a2f" });
            lockDouble.lock.locked = true;
            root.is(everything.map(action => gestures.run(action)), everything.map(() => false), "nothing runs behind the lock");
            root.is([CortetsuHypr.sent.length, Players.calls.length, lockDouble.asked, CortetsuNotifications.toggled], [0, 0, 0, 0], "and nobody was asked");
            lockDouble.lock.locked = false;
            CortetsuHypr.activeToplevel = null;

            root.is(gestures.run("window:close"), false, "no window in front");
            root.is(CortetsuHypr.sent, [], "Hyprland is not asked");
            CortetsuHypr.activeToplevel = ({ address: "1a2f" });
            gestures.run("window:close"); gestures.run("window:maximize");
            root.is(CortetsuHypr.sent, ['hl.dsp.window.close({ window = "address:0x1a2f" })',
                'hl.dsp.window.fullscreen({ mode = "maximized", window = "address:0x1a2f" })'], "the window in front");

            gestures.run("media:playPause"); gestures.run("media:next"); gestures.run("media:previous");
            root.is(Players.calls, ["toggle", "next", "previous"], "the player");
            CortetsuHypr.sent = [];
            gestures.run("surface:overview");
            root.is(CortetsuHypr.sent, ['hl.dsp.global("cortetsu:overview")'], "a surface, by its own shortcut");
            CortetsuHypr.focusedFullscreen = true;
            root.is(gestures.run("surface:launcher"), false, "the launcher does not open over a full screen");
            CortetsuHypr.focusedFullscreen = false;
            gestures.run("lock");
            root.is(lockDouble.asked, 1, "locks");
            gestures.run("dnd");
            root.is(CortetsuNotifications.toggled, 1, "do not disturb");
            root.is([gestures.run("app:org.demo.Claves"), Apps.launched], [true, ["org.demo.Claves"]], "an installed application");
            root.is(gestures.run("app:no.existe"), false, "an application that is gone");
            root.is(gestures.run("rm -rf"), false, "unknown");
            root.is(Object.keys(Pressed.shortcuts).sort(), ["gesture-3-left", "gesture-4-down"], "one shortcut for each gesture of the shell");
            Players.calls = [];
            Pressed.shortcuts["gesture-3-left"].pressed();
            CortetsuConfig.gestures = { "3:left": "media:previous" };
            Pressed.shortcuts["gesture-3-left"].pressed();
            root.is(Players.calls, ["next", "previous"], "the action of that moment");
            gestures.run("capture:area"); gestures.run("capture:record"); gestures.run("surface:launcher");
            root.is(CortetsuShellState.launcherToggles, 1, "the launcher, without a program in between");
            done.start();
        }
    }
    Timer { id: done; interval: 600; onTriggered: { console.log("GESTURE_DONE", root.checks); Qt.quit(); } }
}
"""

DOUBLES = {
    "modules/CortetsuHypr.qml": """pragma Singleton
import Quickshell
Singleton { property var activeToplevel: null; property bool focusedFullscreen: false; property var sent: []
    function dispatchAction(action) { sent = [...sent, action.lua]; return true; } }
""",
    "modules/CortetsuShellState.qml": """pragma Singleton
import Quickshell
Singleton { property int launcherToggles: 0; function toggleLauncher(screen) { launcherToggles++; } }
""",
    "modules/CortetsuConfig.qml": """pragma Singleton
import Quickshell
Singleton { property var gestures: ({ "3:left": "media:next" }) }
""",
    "components/misc/Pressed.qml": """pragma Singleton
import Quickshell
Singleton { property var shortcuts: ({}) }
""",
    "components/misc/CustomShortcut.qml": """import QtQuick
QtObject { property string name; property string description; signal pressed()
    Component.onCompleted: Pressed.shortcuts[name] = this }
""",
    "services/Players.qml": """pragma Singleton
import QtQml
import Quickshell
Singleton { id: root; property var calls: []
    property QtObject active: QtObject {
        function togglePlaying() { root.calls = [...root.calls, "toggle"]; }
        function next() { root.calls = [...root.calls, "next"]; }
        function previous() { root.calls = [...root.calls, "previous"]; }
    } }
""",
    "services/CortetsuNotifications.qml": """pragma Singleton
import Quickshell
Singleton { property int toggled: 0; function toggleDnd() { toggled++; } }
""",
    "modules/launcher/services/Apps.qml": """pragma Singleton
import Quickshell
Singleton { property var launched: []
    function launch(entry) { if (entry) launched = [...launched, entry.id]; return !!entry; } }
""",
}

with tempfile.TemporaryDirectory(prefix="cortetsu-gesture-") as temporary:
    folder = Path(temporary)
    for name in ("modules/GestureShortcuts.qml", "modules/Gestures.js", "modules/CortetsuHyprActions.js"):
        (folder / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / name, folder / name)
    for name, body in DOUBLES.items():
        (folder / name).parent.mkdir(parents=True, exist_ok=True)
        (folder / name).write_text(body)
    (folder / "shell.qml").write_text(SHELL)
    applications = folder / ".local/share/applications"
    applications.mkdir(parents=True)
    (applications / "org.demo.Claves.desktop").write_text("[Desktop Entry]\nType=Application\nName=Claves\nExec=true\n")
    (folder / "run").mkdir(mode=0o700)
    (folder / "bin").mkdir()
    calls = folder / "calls.log"
    fake = folder / "bin/cortetsu"
    fake.write_text(f'#!/bin/sh\necho "$*" >> "{calls}"\n')
    fake.chmod(0o755)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(folder / "run"), "HOME": str(folder),
           "XDG_DATA_HOME": str(folder / ".local/share"), "XDG_DATA_DIRS": str(folder / "none"),
           "PATH": f"{folder / 'bin'}:{os.environ['PATH']}", "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "GESTURE_DONE 16" in output, output[-4000:]
    for marker in ("GESTURE_FAIL", "TypeError", "ReferenceError", "Unable to assign"):
        assert marker not in output, output[-4000:]
    # Two detached processes: their order is not promised.
    assert sorted(calls.read_text().splitlines()) == ["shell ipc picker open", "shell ipc picker record"], calls.read_text()

print("PASS: gestures reach their owner, and none does anything behind the lock")
