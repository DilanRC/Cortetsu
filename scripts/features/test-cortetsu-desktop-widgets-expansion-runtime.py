#!/usr/bin/env python3
"""Draw every desktop widget type and verify hidden state survives a restart."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = '''import QtQuick
import Quickshell
import "modules"
import "modules/dashboard"
import "modules/desktop"
import "modules/desktop/DesktopLayout.js" as DesktopLayout
import "services"

ShellRoot {
    id: root
    readonly property bool reload: Quickshell.env("WIDGET_RELOAD") === "1"
    property bool optionsRead: false

    FloatingWindow {
        implicitWidth: 900; implicitHeight: 640
        Grid {
            columns: 3
            spacing: 10
            Repeater {
                id: widgets
                model: DesktopLayout.types
                delegate: DesktopWidget {
                    required property string modelData
                    item: ({ type: modelData, size: "m" })
                    live: false
                    editing: true
                }
            }
        }
    }
    // Every type the service offers has a view behind it.
    // The faces of a clock and the hours of the weather are drawn from what is
    // stored, and only what the layout knows is stored.
    Column {
        visible: false
        Repeater {
            id: options
            model: [{ type: "clock", size: "m", face: "stack" }, { type: "clock", size: "s", face: "dial" }, { type: "weather", size: "m", hours: true }]
            delegate: DesktopWidget {
                required property var modelData
                item: DesktopLayout.sanitise(modelData)
                live: false
            }
        }
    }
    // Hours that are all the same draw their line in the middle, not on the floor.
    DashHourChart {
        id: evenHours
        width: 400; height: 200
        hours: [20, 20, 20].map((tempC, i) => ({ tempC, hour: i }))
    }
    DashHourChart {
        id: spreadHours
        width: 400; height: 200
        hours: [10, 20, 30].map((tempC, i) => ({ tempC, hour: i }))
    }
    function wrongOptions(): string {
        const middle = (evenHours.plotTop + evenHours.plotBottom) / 2;
        if (evenHours.points.some(point => point.y !== middle))
            return `even hours at ${evenHours.points.map(point => point.y)}, not ${middle}`;
        if (spreadHours.points[0].y !== spreadHours.plotBottom || spreadHours.points[2].y !== spreadHours.plotTop)
            return "the hours do not fill the plot";
        const [stack, dial, weather] = [0, 1, 2].map(index => options.itemAt(index));
        const plain = DesktopLayout.sizeOf({ type: "weather", size: "m" });
        if (!(stack.height > stack.width) || dial.width !== dial.height)
            return "faces keep the box of the line";
        if (weather.height !== plain.h + DesktopLayout.hoursHeight)
            return "the hours have no room";
        if (DesktopLayout.sanitise({ type: "clock", face: "cuckoo" }).face !== undefined
            || DesktopLayout.sanitise({ type: "note", face: "dial", hours: true }).face !== undefined)
            return "an unknown face was stored";
        // The agenda is offered only with Google Calendar on.
        const wasOn = CortetsuConfig.integrationEnabled("INT-PROD-01");
        const offered = [false, true].map(on => {
            CortetsuConfig.setIntegrationEnabled("INT-PROD-01", on);
            return DesktopWidgets.info("agenda") !== null;
        });
        CortetsuConfig.setIntegrationEnabled("INT-PROD-01", wasOn);
        if (offered[0] || !offered[1] || DesktopWidgets.info("focus") === null)
            return `catalogue ${offered}`;
        return "";
    }
    function undrawn(): string {
        const missing = [];
        for (let i = 0; i < widgets.count; i++) {
            const widget = widgets.itemAt(i);
            const loader = Array.from(widget.children).find(child => child.sourceComponent !== undefined);
            // The weather view is itself a Loader, by URL.
            const view = loader?.item?.setSource ? loader.item.item : loader?.item;
            if (view?.widget !== widget)
                missing.push(widget.type);
            // The cover ends inside its card, under the header.
            if (view?.coverSize > widget.height - widget.pad * 2 - widget.headerHeight)
                missing.push(widget.type + " (cover out of its card)");
        }
        return widgets.count > 0 && widgets.count === DesktopLayout.types.length ? missing.join(",") : `count ${widgets.count}`;
    }
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            if (!CortetsuConfig.loaded)
                return;
            const wrong = root.undrawn() || (root.optionsRead ? "" : root.wrongOptions());
            root.optionsRead = true;
            if (wrong !== "") {
                console.log("WIDGETS_UNDRAWN", wrong);
                Qt.quit();
                return;
            }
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
    (folder / "shell.qml").write_text(SHELL)
    # The weather widget is drawn here; the real service would look the
    # machine's location up on the internet.
    (folder / "services/Weather.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    property var cc: null
    property string icon: ""
    property string temp: ""
    property string description: ""
    property string city: ""
    property bool available: true
    property var hourlyForecast: []
}
""")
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
        assert "WIDGETS_UNDRAWN" not in output, output

print("PASS: every desktop widget type draws its view, and a hidden widget stays in its monitor's editor across restart")
