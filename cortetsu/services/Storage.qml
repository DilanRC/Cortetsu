pragma Singleton

import QtCore
import QtQuick
import Quickshell

Singleton {
    id: root

    // Sampling runs only while a visible view holds a reference.
    property int consumers: 0

    // The root filesystem, in bytes: { mount, used, total, free, perc }.
    property var primaryDisk: null
    readonly property real percentage: primaryDisk?.perc ?? 0

    // startup inventory: cortetsu:storage-probe (on-demand resource view)
    WatchProcess {
        id: probe
        // QML has no statvfs. Free space moves over minutes: 15 s.
        command: [StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.local/bin/cortetsu-hardware-probe", "--disk", "--watch", "15"]
        active: root.consumers > 0
        onSample: reading => {
            const disk = reading.disk;
            root.primaryDisk = disk?.total > 0 ? Object.assign({ perc: disk.used / disk.total }, disk) : null;
        }
    }
}
