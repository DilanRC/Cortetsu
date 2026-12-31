pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The privacy of the clipboard history (docs/PRIVACY.md): pausing it, what
// expires and the applications it does not listen to. `cortetsu-privacy` does
// the work and answers with counts and times, never with what was copied. Here
// is what it last said and, while something is due to expire, the clock.
Singleton {
    id: root

    // The answer of `cortetsu-privacy status`, or null until it is asked.
    property var status: null
    property string failure: ""
    readonly property bool busy: helper.running
    readonly property bool paused: status?.paused ?? false
    // { recorded: epoch in seconds }
    readonly property var expiring: status?.expiring ?? ({})
    property var pending: []
    // One order was answered; `ok` false leaves the reason in `failure`.
    signal answered(ok: bool)

    function ask(args: var): void {
        // Reading twice says the same: only the orders wait for their turn.
        if (args[0] === "status" && (helper.running || pending.length > 0))
            return;
        pending = pending.concat([args]);
        next();
    }
    function refresh(): void { ask(["status"]); }
    // Without minutes, until it is resumed.
    function pause(minutes: int): void { ask(minutes > 0 ? ["pause", String(minutes)] : ["pause"]); }
    function resume(): void { ask(["resume"]); }
    function expire(recorded: string, minutes: int): void { ask(["expire", recorded, minutes > 0 ? String(minutes) : "off"]); }
    function exclude(windowClass: string, on: bool): void { ask(["exclude", windowClass, on ? "on" : "off"]); }

    function next(): void {
        if (helper.running || pending.length === 0)
            return;
        helper.command = ["cortetsu-privacy"].concat(pending[0]);
        pending = pending.slice(1);
        helper.running = true;
    }

    // startup inventory: cortetsu:clipboard-privacy
    Process {
        id: helper
        stdout: StdioCollector { id: answer }
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            root.failure = code === 0 ? "" : complaint.text.trim().replace(/^cortetsu-privacy: /, "") || qsTr("No se pudo consultar el portapapeles");
            if (code === 0)
                root.status = JSON.parse(answer.text);
            // A sweep that cannot be done now is not asked for at once again.
            if (command[1] === "sweep")
                root.holdUntil = code === 0 ? 0 : Date.now() + 300000;
            root.arm();
            deadlines.reload();
            root.answered(code === 0);
            Qt.callLater(root.next);
        }
    }

    // When the next one is due, in milliseconds; 0 when nothing expires.
    property real due: 0
    property real holdUntil: 0
    FileView {
        id: deadlines
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/cortetsu/clipboard/expiry.json`
        printErrors: false
        onLoaded: {
            let all = [];
            try {
                all = Object.values(JSON.parse(text())).filter(value => Number.isFinite(value));
            } catch (error) {}
            root.due = all.length > 0 ? Math.min(...all) * 1000 : 0;
            root.arm();
        }
        onLoadFailed: { root.due = 0; clock.stop(); }
    }
    // It wakes at the deadline and, as this clock stops while the computer
    // sleeps, at least every five minutes until then. Off with nothing pending.
    function arm(): void {
        if (due > 0) {
            clock.interval = Math.max(250, Math.min(300000, Math.max(due, holdUntil) - Date.now()));
            clock.restart();
        }
    }
    Timer {
        id: clock
        onTriggered: Date.now() >= Math.max(root.due, root.holdUntil) ? root.ask(["sweep"]) : root.arm()
    }
}
