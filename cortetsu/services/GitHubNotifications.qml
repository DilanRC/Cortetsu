pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"

// GitHub notifications (INT-DEV-01), opt-in. While enabled, polls
// cortetsu-github every five minutes; the helper announces new unread items
// through the notification center with the user's own `gh` login. While
// disabled no timer runs and no process starts.
Singleton {
    id: root

    readonly property string integrationId: "INT-DEV-01"
    readonly property bool enabled: CortetsuConfig.integrationEnabled(integrationId)
    // idle | running | ready | error
    property string state: "idle"
    property string error: ""
    property int unread: 0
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
        unread = 0;
    }

    property Timer timer: Timer {
        interval: 300000
        repeat: true
        running: root.enabled
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // startup inventory: cortetsu:github-notifications (opt-in, every 5 min)
    property Process probe: Process {
        command: ["cortetsu-github", "poll"]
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
