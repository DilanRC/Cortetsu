pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell.Io
import "Health.js" as Health

// F5 H-2: disk health (SMART through UDisks2, hwmon) and failed systemd units
// for the health banner. One short probe run when the summary opens and then
// every ten minutes while it stays open; never in the background, never when
// the page is not on screen. Reopening within a minute reuses the last answer.
Item {
    id: root

    visible: false

    // True only while the summary page is on screen.
    property bool active: false
    // The last good answer (see Health.parseProbe), or null before the first.
    property var data: null
    // "idle" before the first run, "loading", "live" or "error". A failed run
    // keeps the previous `data`, so a hiccup does not hide a real alert.
    property string status: "idle"

    readonly property int intervalMs: 600000
    readonly property int minGapMs: 60000
    property double lastRunAt: 0

    readonly property string probePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation) +
        "/.local/bin/cortetsu-hardware-probe"

    function refresh(force): void {
        if (!root.active || probe.running)
            return;
        if (!force && root.lastRunAt > 0 && Date.now() - root.lastRunAt < root.minGapMs)
            return;
        root.lastRunAt = Date.now();
        root.status = "loading";
        probe.running = true;
    }

    function accept(text): void {
        const parsed = Health.parseProbe(text);
        if (parsed === null) {
            root.status = "error";
            return;
        }
        root.data = parsed;
        root.status = "live";
    }

    onActiveChanged: root.refresh(false)

    Timer {
        interval: root.intervalMs
        repeat: true
        running: root.active
        onTriggered: root.refresh(true)
    }

    // startup inventory: cortetsu:hardware-health
    Process {
        id: probe
        command: [root.probePath, "--health"]

        stdout: StdioCollector {
            onStreamFinished: root.accept(text)
        }

        // A run that ended without a word (not started, killed) is an error,
        // not an endless "loading".
        onRunningChanged: if (!running && root.status === "loading") guard.restart()
    }

    Timer {
        id: guard
        interval: 1500
        onTriggered: if (root.status === "loading") root.status = "error"
    }
}
