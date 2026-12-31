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
    // The last order gave no answer to be trusted: `status` is an older one.
    property bool stale: false
    // Why what is due has not gone yet, in words, or "".
    readonly property string waiting: ({
        listener: qsTr("clipse vigila el portapapeles por su cuenta; se borrará al volver a iniciar sesión"),
        open: qsTr("clipse está abierto; se borrará al cerrarlo")
    })[status?.waiting ?? ""] ?? ""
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
    function sweep(): void { holdUntil = 0; ask(["sweep"]); }
    function forget(recorded: string): void { ask(["forget", recorded]); }
    function pin(recorded: string, on: bool): void { ask(["pin", recorded, on ? "on" : "off"]); }
    // Everything not pinned up to `newest`, the last one that was on screen.
    function clear(newest: string): void { ask(["clear", newest]); }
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
            let ok = false;
            // Whatever comes back, the next order goes: a broken answer must
            // not leave the ones behind it waiting.
            try {
                const said = code === 0 ? JSON.parse(answer.text) : null;
                ok = typeof said?.watcher === "string" && typeof said.expiring === "object" && said.expiring !== null;
                if (ok)
                    root.status = said;
            } catch (error) {
            } finally {
                root.stale = !ok;
                root.failure = ok ? "" : code !== 0 && complaint.text.trim().replace(/^cortetsu-privacy: /, "") || qsTr("No se pudo consultar el portapapeles");
                // A sweep that cannot be done now is not asked for at once again.
                if (command[1] === "sweep")
                    root.holdUntil = ok && !root.status.overdue ? 0 : Date.now() + 300000;
                root.arm();
                deadlines.reload();
                root.answered(ok);
                Qt.callLater(root.next);
            }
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
