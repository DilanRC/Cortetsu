pragma Singleton

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Sampling runs only while a visible view holds a reference.
    property int consumers: 0

    property string name: "CPU"
    property real percentage: 0
    property bool sampled: false
    property real temperature: 0
    property real previousTotal: 0
    property real previousIdle: 0

    function readStats(raw: string): void {
        const line = raw.split("\n").find(value => value.startsWith("cpu "));
        if (!line)
            return;
        const values = line.trim().split(/\s+/).slice(1).map(Number);
        const idle = (values[3] ?? 0) + (values[4] ?? 0);
        const total = values.reduce((sum, value) => sum + (Number.isFinite(value) ? value : 0), 0);
        const deltaTotal = total - root.previousTotal;
        const deltaIdle = idle - root.previousIdle;
        if (root.previousTotal > 0 && deltaTotal > 0) {
            root.sampled = true;
            root.percentage = Math.max(0, Math.min(1, 1 - deltaIdle / deltaTotal));
        }
        root.previousTotal = total;
        root.previousIdle = idle;
    }

    FileView {
        id: cpuInfo
        path: "/proc/cpuinfo"
        onLoaded: {
            const model = text().split("\n").find(line => line.startsWith("model name"));
            if (model)
                root.name = model.split(":").slice(1).join(":").trim() || root.name;
        }
    }

    FileView {
        id: cpuStats
        path: "/proc/stat"
        onLoaded: root.readStats(text())
    }

    // startup inventory: cortetsu:cpu-temperature (on-demand resource view)
    Process {
        id: temperature
        // Same CPU package sensor as Hardware Center (k10temp/zenpower/coretemp).
        command: [StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.local/bin/cortetsu-hardware-probe", "--cpu-temp"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value = JSON.parse(text).temp_c;
                    if (typeof value === "number" && Number.isFinite(value))
                        root.temperature = value;
                } catch (_) {}
            }
        }
    }

    Timer {
        running: root.consumers > 0
        triggeredOnStart: true
        repeat: true
        interval: 2000
        onTriggered: cpuStats.reload()
    }

    // The sensor lives under a hwmon directory whose number changes between
    // boots and QML cannot list directories, so it still goes through the
    // probe. A package temperature moves over minutes: 10 s instead of the 2 s
    // of the load keeps the process off the load's cadence (5x fewer launches).
    Timer {
        running: root.consumers > 0
        triggeredOnStart: true
        repeat: true
        interval: 10000
        onTriggered: temperature.running = true
    }
}
