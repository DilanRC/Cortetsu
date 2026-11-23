#!/usr/bin/env python3
"""Load desktop metric widgets and verify hidden state survives a restart."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = '''import QtQuick
import Quickshell
import "modules"
import "modules/desktop"
import "services"

ShellRoot {
    id: root
    readonly property bool reload: Quickshell.env("WIDGET_RELOAD") === "1"

    FloatingWindow {
        implicitWidth: 900; implicitHeight: 640
        Grid {
            columns: 3
            spacing: 10
            Repeater {
                model: ["cpu", "memory", "radeon", "nvidia", "temperature", "orbital", "actions"]
                delegate: DesktopWidget {
                    required property string modelData
                    item: ({ type: modelData, size: "m" })
                    live: false
                    editing: true
                }
            }
        }
    }
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            if (!CortetsuConfig.loaded)
                return;
            const monitor = Quickshell.screens[0]?.name ?? "";
            if (root.reload) {
                const item = DesktopWidgets.items.find(entry => entry.type === "nvidia" && entry.hidden);
                if (item && DesktopWidgets.idsFor(monitor).includes(item.id)
                    && !DesktopWidgets.idsFor(monitor, false).includes(item.id))
                    console.log("WIDGETS_RESTORED");
                Qt.quit();
            } else if (!DesktopWidgets.items.some(entry => entry.type === "nvidia")) {
                const id = DesktopWidgets.add("nvidia", monitor);
                DesktopWidgets.setHidden(id, true);
                if (DesktopWidgets.entry(id)?.hidden && DesktopWidgets.idsFor(monitor).includes(id)
                    && !DesktopWidgets.idsFor(monitor, false).includes(id))
                    console.log("WIDGETS_HIDDEN");
            } else if (CortetsuConfig.saveState === "saved") {
                Qt.quit();
            }
        }
    }
}
'''


with tempfile.TemporaryDirectory(prefix="cortetsu-desktop-widgets-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    for item in (ROOT / "base/utils").iterdir():
        target = folder / "utils" / item.name
        if not target.exists():
            (shutil.copytree if item.is_dir() else shutil.copy)(item, target)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    config = home / ".config/cortetsu"
    config.mkdir(parents=True)
    (config / "preferences.json").write_text('{"schema":1,"desktopWidgets":[]}')
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
           "XDG_CACHE_HOME": str(home / ".cache")}
    env.pop("WAYLAND_DISPLAY", None)
    for reload, marker in (("0", "WIDGETS_HIDDEN"), ("1", "WIDGETS_RESTORED")):
        result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")],
                                env=dict(env, WIDGET_RELOAD=reload), capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        assert result.returncode == 0 and marker in output, output
        for forbidden in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
            assert forbidden not in output, output

print("PASS: desktop metric widgets load, and a hidden widget stays in its monitor's editor across restart")
