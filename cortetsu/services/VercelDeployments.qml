pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"

// Failed Vercel deployments (INT-DEV-02), opt-in. While enabled, polls
// cortetsu-vercel every ten minutes; the helper announces new failed deployments
// through the notification center with the user's own `vercel` login. While
// disabled no timer runs and no process starts.
// Derived from GitHubNotifications.qml; see cortetsu-vercel for when to extract.
Singleton {
    id: root

    readonly property string integrationId: "INT-DEV-02"
    readonly property bool enabled: CortetsuConfig.integrationEnabled(integrationId)
    // idle | running | ready | error
    property string state: "idle"
    property string error: ""
    // Failures of the last 7 days, capped at 20 by the helper.
    property int failed: 0
    property date checkedAt: new Date()

    function poll(): void {
        if (!enabled || probe.running)
            return;
        state = "running";
        probe.running = true;
    }

    // Enabling polls through the timer's triggeredOnStart.
    onEnabledChanged: if (!enabled) {
        probe.running = false;
        state = "idle";
        error = "";
        failed = 0;
    }

    property Timer timer: Timer {
        interval: 600000
        repeat: true
        running: root.enabled
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // startup inventory: cortetsu:vercel-deployments (opt-in, every 10 min)
    property Process probe: Process {
        command: ["cortetsu-vercel", "poll"]
        stdout: StdioCollector { id: output }
        onExited: code => {
            if (!root.enabled)
                return;
            // Re-enabled while the stopped poll was exiting: poll now.
            if (root.state !== "running") {
                root.poll();
                return;
            }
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
