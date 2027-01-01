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
        open: qsTr("clipse está abierto; se borrará al cerrarlo"),
        unreadable: qsTr("una imagen no se puede leer ahora; se reintentará"),
        damaged: qsTr("la lista de caducidades está dañada; se empieza otra al marcar un elemento")
    })[status?.waiting ?? ""] ?? ""
    // The last copies that did not get into the history and why:
    // { text | image | copy: { reason, at, count } }.
    property var lost: ({})
    // The same in words, or "".
    readonly property string loss: {
        const kind = ["text", "image", "copy"].find(kind => kind in lost);
        if (kind === undefined)
            return "";
        const said = ({
            text: qsTr("no se guardó el último texto copiado"),
            image: qsTr("no se guardó la última imagen copiada"),
            copy: qsTr("no se guardó la última copia")
        })[kind];
        return lost[kind].reason === "busy" ? qsTr("Historial ocupado: %1").arg(said) : said.charAt(0).toUpperCase() + said.slice(1);
    }
    property var pending: []
    // One order was answered; `ok` false leaves the reason in `failure`.
    signal answered(ok: bool)

    function isMap(value: var): bool { return typeof value === "object" && value !== null && !Array.isArray(value); }
    // A broken or foreign answer is valid JSON too: only one that says
    // everything, and with the right types, replaces the last one.
    function valid(said: var): bool {
        const count = value => Number.isInteger(value) && value >= 0;
        return isMap(said) && ["cortetsu", "clipse", "none", "partial", "mixed"].includes(said.watcher)
            && isMap(said.expiring) && Object.values(said.expiring).every(at => Number.isFinite(at) && at >= 0)
            && typeof said.paused === "boolean" && Number.isFinite(said.until) && typeof said.known === "boolean"
            && [said.count, said.pinned, said.images, said.overdue].every(count) && typeof said.waiting === "string"
            && (said.excluded === null || Array.isArray(said.excluded) && said.excluded.every(name => typeof name === "string"));
    }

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
                ok = root.valid(said);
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
                losses.reload();
                root.answered(ok);
                Qt.callLater(root.next);
            }
        }
    }

    // Whoever stores a copy answers to nobody: what it could not keep, it writes here.
    FileView {
        id: losses
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/cortetsu/clipboard-store.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let said = {};
            try {
                said = JSON.parse(text());
            } catch (error) {}
            const kept = {};
            for (const kind of ["text", "image", "copy"])
                if (typeof said?.[kind]?.reason === "string")
                    kept[kind] = said[kind];
            root.lost = kept;
        }
        onLoadFailed: root.lost = {}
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
