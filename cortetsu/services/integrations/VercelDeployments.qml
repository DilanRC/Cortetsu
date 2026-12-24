import QtQuick
import Quickshell
import Quickshell.Io

// Failed Vercel deployments (INT-DEV-02), opt-in: Integrations loads
// this file only while it is enabled. Polls cortetsu-vercel every ten minutes;
// the helper announces new failed deployments through the notification center
// with the user's own `vercel` login.
// Derived from GitHubNotifications.qml; see cortetsu-vercel for when to extract.
QtObject {
    id: root

    // idle | running | ready | error
    property string state: "idle"
    property string error: ""
    // Failures of the last 7 days, capped at 20 by the helper.
    property int failed: 0
    property date checkedAt: new Date()

    function poll(): void {
        if (probe.running)
            return;
        state = "running";
        probe.running = true;
    }

    property Timer timer: Timer {
        interval: 600000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // startup inventory: cortetsu:vercel-deployments (opt-in, every 10 min)
    property Process probe: Process {
        command: ["cortetsu-vercel", "poll"]
        stdout: StdioCollector { id: output }
        onExited: code => {
            // Not IntegrationProbe.parse: this helper answers counts, not a list.
            let data = null;
            try { data = code === 0 ? JSON.parse(output.text) : null; } catch (failure) {}
            root.checkedAt = new Date();
            if (data && typeof data.failed === "number" && typeof data.error === "string") {
                root.failed = data.failed;
                root.error = data.error;
            } else {
                root.error = qsTr("cortetsu-vercel terminó con el código %1").arg(code);
            }
            root.state = root.error === "" ? "ready" : "error";
        }
    }
}
