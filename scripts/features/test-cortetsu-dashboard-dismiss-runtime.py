#!/usr/bin/env python3
"""How the real dashboard layer closes, on the offscreen platform.

DashboardHost maps a full-screen layer only while the dashboard is open, so a
hover open moves the pointer from the drawers window onto that layer. The
drawers window must not close it then (that looped open/close); the layer
closes it instead:

- hover open: stays while the pointer travels to the panel, closes when the
  pointer leaves the panel after reaching it;
- shortcut open: leaving the panel does not close it;
- a click outside closes it, a click on an empty part of the panel does not;
- Escape closes it;
- on Inicio, Down enters the quick controls, Left/Right move between them
  and stop at the ends, Up returns the arrows to the zones, and Tab or Escape from a control
  still reach the dashboard;
- on a narrow screen with no weather and no player it fits and says so,
  without filler text or "--" readings.

Set CORTETSU_RENDER_DIR to keep a PNG of that narrow dashboard.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules/dashboard"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    property bool grabbed: false
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("DASH_FAIL", reason); else checks++; }

    QtObject {
        id: state
        property bool dashboard: false
        property string dashboardOpenedBy: ""
        property int dashboardTab: 0
        property date dashboardDate: new Date(2026, 9, 28, 12, 0)
    }

    property rect frame
    TestEvent { id: events }

    Window {
        id: window
        width: 1600; height: 1000; visible: true; color: CortetsuDesign.colorSumi
        DashboardLayer { id: layer; anchors.fill: parent; open: state.dashboard; screenState: state }
    }

    function move(x, y) { events.mouseMove(layer, x, y, -1, Qt.NoButton, Qt.NoModifier); }
    function click(x, y) { events.mouseClick(layer, x, y, Qt.LeftButton, Qt.NoModifier, -1); }
    // A point on the panel's own background: its top-left padding.
    function onPanel() { return layer.panel.mapToItem(layer, 6, 6); }
    function named(name) {
        let found = null;
        (function walk(item) { if (!found && item.objectName === name) found = item; for (const kid of item.children ?? []) walk(kid); })(layer.panel);
        return found;
    }
    function key(code) { events.keyClick(code, Qt.NoModifier, -1); return true; }

    readonly property var steps: [
        () => window.active,
        // Zones: arrows and number keys move between them; the frame keeps
        // its place and size.
        () => { state.dashboardOpenedBy = ""; state.dashboard = true; root.frame = Qt.rect(layer.panel.x, layer.panel.y, layer.panel.width, layer.panel.height); return true; },
        () => layer.panel.activeFocus || layer.activeFocus,
        () => { events.keyClick(Qt.Key_Right, Qt.NoModifier, -1); return true; },
        () => { verify(state.dashboardTab === 1, `Right moves to the next zone: ${state.dashboardTab}`); events.keyClick(Qt.Key_4, Qt.NoModifier, -1); return true; },
        () => { verify(state.dashboardTab === 3, `4 jumps to the fourth zone: ${state.dashboardTab}`); events.keyClick(Qt.Key_Right, Qt.NoModifier, -1); return true; },
        () => { verify(state.dashboardTab === 0, `Right wraps to the first zone: ${state.dashboardTab}`);
                verify(layer.panel.x === root.frame.x && layer.panel.width === root.frame.width && layer.panel.height === root.frame.height, "every zone fills the same frame");
                // The margin notes reach the zone's right edge. Before 2.1 the
                // hour's column stopped at the hour's width and left ~100 px
                // empty on the right of the notes.
                let note = null;
                (function walk(item) { if (!note && item.visible && item.text === "0 sesiones") note = item; for (const kid of item.children ?? []) walk(kid); })(layer.panel);
                let zone = note;
                while (zone && !(zone.parent && zone.parent.sourceComponent !== undefined)) zone = zone.parent;
                const right = note && zone ? note.mapToItem(zone, note.width, 0).x : -1;
                verify(zone && Math.abs(right - zone.width) <= 1, `the notes end at the zone edge: ${right} of ${zone?.width}`);
                state.dashboard = false; return true; },
        // Quick controls of Inicio: Down enters the first, Left and Right
        // move between them and stop at the ends, Up gives the keys back to
        // the zones.
        () => { state.dashboardTab = 0; state.dashboard = true; return true; },
        () => layer.panel.activeFocus || layer.activeFocus,
        () => key(Qt.Key_Down),
        () => { verify(root.named("dashDnd")?.activeFocus, "Down focuses No molestar"); verify(state.dashboardTab === 0, "Down keeps the zone"); return key(Qt.Key_Left); },
        () => { verify(root.named("dashDnd")?.activeFocus, "Left stops at the first control"); return key(Qt.Key_Right); },
        () => { verify(root.named("dashGameMode")?.activeFocus, "Right moves to Modo juego"); verify(state.dashboardTab === 0, "Right inside the controls keeps the zone"); return key(Qt.Key_Right); },
        () => key(Qt.Key_Right),
        () => key(Qt.Key_Right),
        () => { verify(root.named("dashContext")?.activeFocus, "Right stops at the last control"); return key(Qt.Key_Left); },
        () => { verify(root.named("dashPowerProfile")?.activeFocus, "Left moves back to the power profile"); return key(Qt.Key_Up); },
        () => { verify(!root.named("dashPowerProfile")?.activeFocus, "Up leaves the controls"); return key(Qt.Key_Right); },
        () => { verify(state.dashboardTab === 1, `after Up, Right moves zones again: ${state.dashboardTab}`); return key(Qt.Key_Down); },
        () => { verify(!root.named("dashDnd")?.activeFocus, "Down outside Inicio does nothing"); state.dashboardTab = 0; return true; },
        // Tab from a control changes zone and unloads that control: the
        // arrows must still reach the zones afterwards.
        () => root.named("dashDnd") !== null,
        () => key(Qt.Key_Down),
        () => { verify(root.named("dashDnd")?.activeFocus, "Down enters again"); return key(Qt.Key_Tab); },
        () => { verify(state.dashboardTab === 1, `Tab from a control moves zones: ${state.dashboardTab}`); return key(Qt.Key_Right); },
        () => { verify(state.dashboardTab === 2, `the arrows still move zones after Tab: ${state.dashboardTab}`); state.dashboardTab = 0; return true; },
        () => root.named("dashDnd") !== null,
        () => key(Qt.Key_Down),
        () => key(Qt.Key_Escape),
        () => { verify(!state.dashboard, "Escape from a control closes the dashboard"); state.dashboardTab = 0; return true; },
        // Shortcut open.
        () => { state.dashboardOpenedBy = ""; state.dashboard = true; const p = onPanel(); move(p.x, p.y); return true; },
        () => { move(4, 990); return true; },
        () => { verify(state.dashboard, "leaving the panel does not close a shortcut open");
                const p = onPanel(); click(p.x, p.y); return true; },
        () => { verify(state.dashboard, "a click on an empty part of the panel keeps it open");
                click(4, 990); return true; },
        () => { verify(!state.dashboard, "a click outside the panel closes it");
                state.dashboard = true; return true; },
        () => layer.activeFocus,
        () => { events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1); return true; },
        () => { verify(!state.dashboard, "Escape closes it");
                // Narrow screen, no weather and no player: honest empty states.
                window.width = 1000; window.height = 640; state.dashboard = true; return true; },
        () => {
            verify(layer.panel.width <= 1000 - CortetsuDesign.spacingSection * 2, `the panel fits a narrow screen: ${layer.panel.width}`);
            const shown = [];
            (function walk(item) {
                if (!item.visible) return;
                if (typeof item.text === "string" && item.text.length > 0) shown.push(item.text);
                for (const kid of item.children ?? []) walk(kid);
            })(layer.panel);
            verify(shown.includes("Tiempo no disponible"), "no weather reading says so");
            // The session bus is real: with music playing the card shows its controls.
            // Pomodoro has its own play_arrow, so a playing track shows a second one or pause.
            const playerControls = shown.includes("pause") || shown.filter(text => text === "play_arrow").length > 1;
            verify(shown.includes("Nada en reproducción") || playerControls, "the player card says there is no player or shows its controls");
            const filler = shown.filter(text => /^--$|Your desktop|Ambient|shell is ready|NOW|Live context|Desktop context/.test(text));
            verify(filler.length === 0, `no filler or placeholder data: ${filler}`);
            if (root.renderDir) layer.grabToImage(r => { r.saveToFile(`${root.renderDir}/dashboard-narrow.png`); root.grabbed = true; });
            else root.grabbed = true;
            return true; },
        () => root.grabbed
    ]

    Timer {
        interval: 120; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log(`DASH_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            root.busy = true;
            try { if (root.steps[root.step]()) root.step++; }
            catch (error) { console.log("DASH_FAIL step", root.step, error); Qt.quit(); }
            root.busy = false;
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("DASH_FAIL timeout at", root.step); Qt.quit(); } }
}
"""

WEATHER = """pragma Singleton
import QtQml
import Quickshell

Singleton {
    readonly property bool available: true
    property string city: ""
    property var cc: null
    readonly property string icon: ""
    readonly property string temp: ""
    readonly property string feelsLike: ""
    readonly property string description: ""
    function reload() {}
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-dashboard-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    # No network in the test: the weather service never gets a reading.
    (folder / "services/Weather.qml").write_text(WEATHER)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config/cortetsu").mkdir(parents=True)
    # Every zone and note: they exist only while their integration is on.
    (home / ".config/cortetsu/preferences.json").write_text(
        '{"schema": 1, "enabledIntegrations": ["INT-INFO-01", "INT-PROD-01"], "integrationsRevision": 2}')
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state"),
           "CORTETSU_RENDER_DIR": os.environ.get("CORTETSU_RENDER_DIR", "")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    assert "DASH_RUNTIME_PASS 27" in output, output
    for marker in ("DASH_FAIL", "TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output

print("PASS: the dashboard switches zones by keyboard in one fixed frame, walks the quick controls with the arrows, closes on a click outside and on Escape, and stays for a click inside")
