pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// One question to `cortetsu-center` and its answer. Setting `args` asks; an
// answer already read in this window, or in the last visit, shows at once and is
// read again behind it when it is old. It lives with the view that needs it: gone with it, and its
// process too.
Scope {
    id: root

    // The Center's Content: keeps the answers of this visit and the menu state.
    required property var center
    property string section: ""
    property var args: []
    // Something to ask about: a view with no repository chosen yet asks nothing.
    property bool active: true
    // Seconds an answer of this visit is good without asking again.
    property int freshFor: 60

    property var data: null
    property var error: null
    property bool stale: false
    property real fetchedAt: 0
    readonly property bool loading: process.running || pending
    readonly property bool ready: data !== null
    // For a CortetsuStateMessage: what to draw while there is nothing to list.
    readonly property string kind: ready ? "empty" : error ? "error" : "loading"

    // Around the change of what a list shows (CenterKeep).
    signal replacing()
    signal replaced()
    signal answered(var data)
    signal failed(var error)

    readonly property string key: JSON.stringify(root.args)
    property bool pending: false
    property bool heard: true

    function reload(): void { root.ask(true); }

    function ask(force: bool): void {
        if (!root.active || root.args.length === 0) return;
        const kept = root.center?.answers?.[root.key];
        if (kept) {
            root.take(kept, true);
            if (!force && Date.now() / 1000 - kept.askedAt < root.freshFor) return;
        }
        if (process.running) {
            root.pending = true;
            process.running = false;
            return;
        }
        root.start();
    }

    function start(): void {
        root.pending = false;
        root.heard = false;
        process.key = root.key;
        process.command = [root.center.helper].concat(Array.from(root.args), root.ready ? ["--json"] : ["--json", "--early"]);
        process.running = true;
    }

    function take(answer: var, kept: bool): void {
        root.error = answer.error ?? null;
        // A failure keeps what was already on screen, and the hour it is from:
        // it says so beside it.
        if (answer.ok) {
            // The same again: nothing on screen has to be made anew.
            if (JSON.stringify(answer.data) !== JSON.stringify(root.data)) {
                root.replacing();
                root.data = answer.data;
                root.replaced();
            }
            root.stale = answer.stale === true;
            root.fetchedAt = answer.fetchedAt ?? 0;
        } else if (answer.error?.code === "auth_required") {
            // What a session read goes with it: the way to sign in takes its place.
            // The place in the list does not: it is there after signing in again.
            root.replacing();
            root.data = null;
            root.replaced();
            root.stale = false;
            root.fetchedAt = 0;
            root.center?.drop(process.key);
        }
        if (kept) return;
        if (answer.ok) {
            root.center?.keep(process.key, answer);
            root.answered(answer.data);
        } else {
            root.failed(answer.error);
        }
        root.center?.heard(root.section, answer);
    }

    function listen(text: string): void {
        if (root.heard || root.pending || process.key !== root.key) return;
        let answer = null;
        try { answer = JSON.parse(text); } catch (_) {}
        // What the last visit read; the answer comes behind it.
        if (answer?.early && answer.ok) return root.take(answer, true);
        root.heard = true;
        if (!answer || typeof answer !== "object" || typeof answer.ok !== "boolean")
            answer = { ok: false, data: null, stale: false, fetchedAt: 0, error: {
                code: "failed", message: qsTr("El Centro no pudo leer la respuesta"),
                next: { label: qsTr("Reintentar"), action: "retry" } } };
        root.take(answer, false);
    }

    onKeyChanged: {
        root.data = null;
        root.error = null;
        root.stale = false;
        root.fetchedAt = 0;
        root.ask(false);
    }
    onActiveChanged: if (active && !ready) ask(false)
    Component.onCompleted: ask(false)

    // startup inventory: cortetsu:center-read (only while its section is open)
    Process {
        id: process
        property string key: ""
        stdout: SplitParser { onRead: line => root.listen(line) }
        onRunningChanged: {
            if (running) return;
            if (root.pending) Qt.callLater(root.start);
            // It could not even start: no output will ever come.
            else if (!root.heard) silence.restart();
        }
    }
    Timer { id: silence; interval: 300; onTriggered: root.listen("") }
}
