pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell.Io
import "Ports.js" as Ports

// F5 H-3: listening ports. One short probe run when the section appears, with
// "Actualizar", and every few seconds only while `active` (the section is on
// screen). Nothing runs in the background: with `active` false the timer is
// off and a late answer is still accepted but starts nothing.
Item {
    id: root

    visible: false

    property bool active: false
    // "loading" until the first answer, then "ready" or "error". A failed run
    // after a good one keeps the list and reports the error beside it.
    property string loadState: "loading"
    property string error: ""
    property var ports: []
    property bool truncated: false
    // Set when the last run failed after an earlier good list.
    property bool stale: false

    readonly property int intervalMs: 5000
    readonly property string probePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation) +
        "/.local/bin/cortetsu-hardware-probe"

    // Stopping a container: what it is called while it stops, and how it ended.
    property string stopping: ""
    property string notice: ""

    function stopContainer(container): void {
        if (stopper.running)
            return;
        root.notice = "";
        root.stopping = container.name;
        stopper.command = [root.probePath, "--container", `stop:${container.id}`];
        stopper.running = true;
    }

    function refresh(): void {
        if (probe.running)
            return;
        probe.exitCode = null;
        probe.output = null;
        probe.answered = false;
        probe.running = true;
    }

    function accept(result): void {
        if (result.state === "ready") {
            root.ports = result.ports;
            root.truncated = result.truncated;
            root.error = "";
            root.stale = false;
            root.loadState = "ready";
        } else if (root.loadState === "ready") {
            // A hiccup does not erase what the user is looking at.
            root.stale = true;
            root.error = result.error;
        } else {
            root.loadState = "error";
            root.error = result.error;
        }
    }

    onActiveChanged: if (active) root.refresh()
    Component.onCompleted: if (active) root.refresh()

    Timer {
        interval: root.intervalMs
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }

    // startup inventory: cortetsu:hardware-ports
    Process {
        id: probe
        command: [root.probePath, "--ports"]
        // Exit code and stdout arrive in either order (null = not yet).
        property var exitCode: null
        property var output: null
        property bool answered: true

        stdout: StdioCollector {
            onStreamFinished: { probe.output = text; probe.report(); }
        }
        onExited: code => { probe.exitCode = code; probe.report(); }
        // A run that ended without a word (not started, killed) is an error,
        // not an endless "loading".
        onRunningChanged: if (!running && !answered) guard.restart()

        function report(): void {
            if (exitCode === null || output === null)
                return;
            const result = Ports.parseList(exitCode, output);
            answered = true;
            exitCode = null;
            output = null;
            guard.stop();
            watchdog.stop();
            root.accept(result);
        }
        onStarted: watchdog.restart()
    }

    // startup inventory: cortetsu:hardware-container-stop
    Process {
        id: stopper
        stdout: StdioCollector { id: stopped }
        onExited: code => {
            root.notice = Ports.stopMessage(code, stopped.text, root.stopping);
            root.stopping = "";
            root.refresh();
        }
        // A probe that never started exits without a code.
        onRunningChanged: if (!running && root.stopping !== "") Qt.callLater(() => {
            if (!stopper.running && root.stopping !== "") {
                root.notice = Ports.stopMessage(1, "", root.stopping);
                root.stopping = "";
            }
        })
    }

    Timer {
        id: guard
        interval: 1500
        onTriggered: if (!probe.answered) {
            probe.answered = true;
            root.accept(Ports.parseList(1, ""));
        }
    }

    // The scan is milliseconds; a run past 10 s is hung.
    Timer {
        id: watchdog
        interval: 10000
        onTriggered: if (!probe.answered) {
            probe.answered = true;
            probe.running = false;
            root.accept(Ports.parseList(1, ""));
        }
    }
}
