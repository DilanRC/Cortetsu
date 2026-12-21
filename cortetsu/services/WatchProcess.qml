import QtQuick
import Quickshell.Io

// A helper that prints one JSON reading per line for as long as `active` holds:
// one process per view that needs it, not one per sample.
Process {
    id: root

    property bool active: false
    signal sample(var reading)

    running: active && !retry.running
    stdout: SplitParser {
        onRead: line => {
            let reading = null;
            try {
                reading = JSON.parse(line);
            } catch (_) {
                return;
            }
            if (reading)
                root.sample(reading);
        }
    }
    // Helper missing or killed: try again, without a tight loop.
    onExited: {
        if (active)
            retry.start();
    }

    readonly property Timer retry: Timer { interval: 5000 }
}
