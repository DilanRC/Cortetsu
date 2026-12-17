pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Sampling runs only while a visible view holds a reference.
    property int consumers: 0

    property list<var> disks: []
    property var manualPrimaryDisk: null
    readonly property var primaryDisk: manualPrimaryDisk ?? disks[0] ?? null
    readonly property real percentage: primaryDisk?.perc ?? 0

    function readDisks(raw: string): void {
        const found = [];
        for (const line of raw.trim().split("\n").slice(1)) {
            const match = line.match(/^\S+\s+(\d+)\s+(\d+)\s+(\d+)\s+\S+\s+(.+)$/);
            if (!match)
                continue;
            const total = Number(match[1]);
            const used = Number(match[2]);
            if (!total || !match[4].startsWith("/"))
                continue;
            found.push({ mount: match[4], used, total, free: Number(match[3]), perc: used / total, hasRoot: match[4] === "/" });
        }
        root.disks = found;
        if (root.manualPrimaryDisk && !found.some(disk => disk.mount === root.manualPrimaryDisk.mount))
            root.manualPrimaryDisk = null;
    }

    // startup inventory: cortetsu:storage-probe (on-demand resource view)
    Process {
        id: probe
        command: ["df", "-kP", "-x", "tmpfs", "-x", "devtmpfs"]
        stdout: StdioCollector { onStreamFinished: root.readDisks(text) }
    }

    // QML has no statvfs and no helper serves every mount (the probe reports the
    // root only), so `df` stays. Free space moves over minutes: 15 s, not 5 s.
    Timer {
        running: root.consumers > 0
        triggeredOnStart: true
        repeat: true
        interval: 15000
        onTriggered: probe.running = true
    }
}
