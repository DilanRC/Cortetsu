pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"
import "Reading.js" as Reading

// Visual game mode, applied by cortetsu-gamemode (see docs/GAME_MODE.md).
// Three things are kept apart:
//   status   what the helper last confirmed; the only source of `enabled`
//   desired  the user's request while it is not yet confirmed (null: none)
//   busy     a helper is running, so the UI can say so
// A QML reload or shell restart starts from `status` and never re-applies.
Singleton {
    id: root

    // INACTIVE, ACTIVE, APPLYING, RESTORING, RECOVERY_REQUIRED or UNKNOWN.
    property string status: "UNKNOWN"
    property string error: ""
    readonly property bool enabled: status === "ACTIVE"
    // Options that no longer hold the value the mode wrote, as last read.
    property var changed: []
    readonly property bool modified: enabled && changed.length > 0
    // Kept here and not read from the helper: a binding to it is evaluated
    // once more while the shell closes, when it has no value.
    property bool running: true
    property bool awaiting: true
    readonly property bool working: running || awaiting
    // A comparison in the background is not the user's request: it does not
    // take the button away, except for the first one, which finds the state.
    property bool settled: false
    readonly property bool busy: working && (helper.action !== "status" || !settled || desired !== null)
    // A pending state (cortetsu-gamemode PENDING) seen while no helper of
    // ours runs was interrupted.
    readonly property bool needsRecovery: !busy && ["APPLYING", "RESTORING", "RECOVERY_REQUIRED"].includes(status)
    property var desired: null
    property int request: 0
    // The same facts in the shared words (Reading.js), for the views.
    readonly property string instance: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    property int revision: 0
    property var reading: Reading.reading("gaming", instance, 0, "hyprland", 0, "unknown", null)
    property var operation: null
    ElapsedTimer { id: clock }

    function notify(title: string, message: string): void {
        Quickshell.execDetached(["notify-send", "--app-name=Cortetsu", title, message]);
    }

    // In a failed state the only safe request is "off", which recovers.
    function toggle(): void { setEnabled(needsRecovery ? false : !(desired ?? enabled)); }

    function setEnabled(on: bool): void {
        desired = on;
        request++;
        operation = Reading.begin(request, "hyprland", on);
        sync();
    }

    // Compare again with Hyprland. Nothing is written: a value changed by
    // someone else stays, and the views say so.
    function check(): void {
        if (!working && desired === null && status !== "INACTIVE")
            run("status");
    }

    // One helper process at a time; a request made during a run waits for it.
    function sync(): void {
        if (working || desired === null)
            return;
        if (status === (desired ? "ACTIVE" : "INACTIVE")) {
            desired = null;
            operation = Reading.step(operation, request, modified ? "divergent" : "applied");
            return;
        }
        run(desired ? "enable" : "disable");
    }

    function run(action: string): void {
        helper.action = action;
        helper.serving = request;
        awaiting = true;
        helper.command = CortetsuHypr.usingLua ? ["cortetsu-gamemode", action] : ["cortetsu-gamemode", action, "--keyword"];
        helper.running = true;
    }

    function finish(text: string): void {
        let reply = null;
        try {
            reply = JSON.parse(text);
        } catch (parseError) {
            // said below
        }
        if (typeof reply?.state !== "string") {
            reply = { state: "UNKNOWN", ok: false, error: qsTr("cortetsu-gamemode no respondió") };
        }
        const wasOn = enabled;
        status = reply.state;
        error = reply.error ?? "";
        changed = reply.changed ?? [];
        settled = true;
        const action = helper.action;
        reading = Reading.accept(reading, Reading.reading("gaming", instance, ++revision, "hyprland", clock.elapsedMs(),
            status === "UNKNOWN" ? "error" : "live", { effective: enabled, changed },
            status === "UNKNOWN" ? "no-answer" : modified ? "external_change" : ""), instance);
        if (action !== "status")
            operation = Reading.step(operation, helper.serving, status === "RECOVERY_REQUIRED" ? "partial"
                : !reply.ok || enabled !== (action === "enable") ? "failed" : modified ? "divergent" : "applied", error);
        awaiting = false;
        if (helper.serving === request && action !== "status")
            desired = null; // answered, success or not; a failure is not retried
        if (!reply.ok)
            notify(qsTr("Modo juego: error"), error);
        else if (CortetsuConfig.toastGameModeChanged && action !== "status" && status !== "UNKNOWN" && wasOn !== enabled)
            notify(enabled ? qsTr("Modo juego activado") : qsTr("Modo juego desactivado"),
                   enabled ? qsTr("Animaciones y efectos reducidos") : qsTr("Configuración de Hyprland restaurada"));
        Qt.callLater(sync);
    }

    Connections {
        target: CortetsuHypr
        function onConfigReloaded(): void { root.check(); }
    }
    Connections {
        target: CortetsuSession
        function onResumed(): void { root.check(); }
    }

    // startup inventory: cortetsu:gamemode-control
    Process {
        id: helper
        property string action: "status"
        property int serving: 0
        running: true
        command: ["cortetsu-gamemode", "status"]
        // A helper that never started (missing from PATH) closes no stream;
        // without this the toggle would stay busy. streamFinished comes
        // before running turns false, so a real reply is never cut short.
        onRunningChanged: {
            root.running = running;
            if (!running)
                Qt.callLater(() => root.awaiting ? root.finish("") : root.sync());
        }
        stdout: StdioCollector {
            onStreamFinished: root.finish(text)
        }
    }

    IpcHandler {
        target: "gameMode"
        function isEnabled(): bool { return root.enabled; }
        function status(): string { return root.status; }
        function changed(): string { return root.changed.join(" "); }
        function toggle(): void { root.toggle(); }
        function enable(): void { root.setEnabled(true); }
        function disable(): void { root.setEnabled(false); }
        function recover(): void { if (root.needsRecovery) root.setEnabled(false); }  // never turns ACTIVE off
    }
}
