import QtQuick
import Quickshell
import Quickshell.Io

// GitHub notifications (INT-DEV-01), opt-in: Integrations loads this file only
// while it is enabled. Polls cortetsu-github every five minutes; the helper
// announces new unread items through the notification center with the user's
// own `gh` login.
QtObject {
    id: root

    // idle | running | ready | error
    property string state: "idle"
    property string error: ""
    property int unread: 0
    property date checkedAt: new Date()

    function poll(): void {
        if (probe.running)
            return;
        state = "running";
        probe.running = true;
    }

    property Timer timer: Timer {
        interval: 300000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // startup inventory: cortetsu:github-notifications (opt-in, every 5 min)
    property Process probe: Process {
        command: ["cortetsu-github", "poll"]
        stdout: StdioCollector { id: output }
        onExited: code => {
            // Not IntegrationProbe.parse: this helper answers counts, not a list.
            let data = null;
            try { data = code === 0 ? JSON.parse(output.text) : null; } catch (failure) {}
            root.checkedAt = new Date();
            if (data && typeof data.unread === "number" && typeof data.error === "string") {
                root.unread = data.unread;
                root.error = data.error;
            } else {
                root.error = qsTr("cortetsu-github terminó con el código %1").arg(code);
            }
            root.state = root.error === "" ? "ready" : "error";
        }
    }
}
