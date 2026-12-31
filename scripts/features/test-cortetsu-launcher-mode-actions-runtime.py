#!/usr/bin/env python3
"""Launcher actions that cannot run are never offered as dead rows.

The upstream defaults that many configs still carry include "Light" and
"Dark" (command ["setMode", ...]). Cortetsu has no command that switches the
mode of the current scheme: the launcher ran `cortetsu theme set <mode>`,
which does not exist, so choosing them did nothing and said nothing.

The real Actions singleton and CortetsuConfig run in Quickshell (offscreen)
with a temporary HOME whose preferences hold one mode action and one ordinary
action.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import "modules"
import "modules/launcher/services"
import "services"
ShellRoot {
    property int waited: 0
    Timer {
        interval: 200; repeat: true; running: true
        onTriggered: {
            if (!CortetsuConfig.loaded && ++parent.waited < 50) return;
            for (const action of Actions.list)
                console.log("ACTION", JSON.stringify({ name: action.name, available: action.available, desc: action.desc }));
            for (const result of Actions.palette("sonido"))
                console.log("PALETTE", JSON.stringify({ id: result.id, name: result.name }));
            console.log("PALETTE_USER_COMMAND", Actions.palette("Lock").some(result => result.name === "Lock"));
            Orbital.libraryView = ({ favoriteTitles: { "/steam/123": "Océano azul" } });
            Orbital.preferences = Object.assign({}, Orbital.preferences, { favorites: ["/steam/123"] });
            const favorite = Actions.palette("fondos: océano")[0];
            console.log("PALETTE_FAVORITE", favorite?.id === "wallpaper:/steam/123");
            // What people type, not only what it is called; without accents.
            const names = text => Actions.palette(text).map(row => row.name);
            console.log("TYPED", JSON.stringify([names("bateria").includes("Batería"), names("monitor").includes("Pantallas"),
                names("escena").includes("Escenas"), names("por que").includes("¿Por qué está así?"), Actions.query(">escena").length > 0]));
            // No battery here: it stays, and says why it does nothing.
            const battery = Actions.list.find(action => action.name === "Batería");
            console.log("DISABLED", JSON.stringify([battery.available, battery.desc]));
            // One found later is known without building the actions again.
            CortetsuPower.hasBattery = true;
            console.log("FOUND", JSON.stringify([battery.available, Actions.list.find(action => action.name === "Batería") === battery]));
            const tasks = () => Actions.list.find(action => action.name === "Tareas").available;
            const off = tasks();
            CortetsuConfig.enabledIntegrations = ["INT-PROD-01", "INT-PROD-02"];
            console.log("TASKS", JSON.stringify([off, tasks(), Actions.list.some(action => action.name === "Centro: Tareas")]));
            // What cannot be taken back waits for a second Enter.
            const out = Actions.list.find(action => action.name === "Borrar");
            const list = { screenState: { launcher: true } };
            out.onClicked(list);
            console.log("REVIEW", JSON.stringify([list.screenState.launcher, Actions.armed, out.desc]));
            Actions.armed = "";
            console.log("REVIEW_CLEARED", out.desc);
            Qt.quit();
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-actions-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "services/CortetsuPower.qml").write_text("pragma Singleton\nimport Quickshell\nSingleton { property bool hasBattery: false; property bool onBattery: false; "
        "property int percent: -1; property string profile: \"balanced\"; function setProfile(name: string): void {} }\n")
    (folder / "shell.qml").write_text(SHELL)
    config = folder / "home/.config/cortetsu"
    config.mkdir(parents=True)
    (config / "preferences.json").write_text(json.dumps({"schema": 1, "actions": [
        {"name": "Dark", "icon": "dark_mode", "description": "Change the scheme to dark mode", "command": ["setMode", "dark"]},
        {"name": "Borrar", "icon": "delete", "description": "Vacía la papelera", "command": ["true"], "dangerous": True},
        {"name": "Lock", "icon": "lock", "description": "Lock the current session", "command": ["loginctl", "lock-session"]},
    ]}))
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    actions = {entry["name"]: entry for entry in (json.loads(line.split("ACTION ", 1)[1])
                                                 for line in output.splitlines() if "ACTION {" in line)}
    # Since 54391510 the inherited mode switch is dropped instead of listed
    # disabled; the user's runnable action stays, after the built-ins.
    names = list(actions)
    assert "Dark" not in actions, names
    assert "Lock" in actions and actions["Lock"]["available"] and actions["Lock"]["desc"] == "Lock the current session", actions
    assert any('"id":"settings:sound"' in line for line in output.splitlines() if "PALETTE {" in line), output
    assert "PALETTE_USER_COMMAND false" in output, output
    assert "PALETTE_FAVORITE true" in output, output
    assert "TYPED [true,true,true,true,true]" in output, output
    assert 'DISABLED [false,"Este equipo no tiene batería' in output, output
    assert "FOUND [true,true]" in output, output
    assert "TASKS [false,true,false]" in output, output
    assert 'REVIEW [true,"Borrar","Intro otra vez' in output, output
    assert "REVIEW_CLEARED Vacía la papelera" in output, output
    assert "Ajustes" in actions and names.index("Ajustes") < names.index("Lock"), names
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output

print("PASS: a mode action the shell cannot run is not offered; ordinary actions stay available after the built-ins")
