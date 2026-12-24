import QtQuick
import Quickshell.Io

// One order to `cortetsu-center` at a time, for what the user asks to be done.
// Asking again drops the order before it; `answered` always gets an object with
// `ok`. While `writing`, the window waits for it even if it was closed.
Item {
    id: root

    required property var center
    property var words: []
    property bool critical: false
    property bool pending: false
    readonly property bool running: process.running || pending
    readonly property bool writing: critical && running

    signal answered(var answer)

    function ask(words: var, critical: bool): void {
        root.words = Array.from(words);
        root.critical = critical;
        // The one before has to be gone first: its end is not this one's answer.
        process.heard = true;
        root.pending = process.running;
        if (process.running) process.running = false;
        else root.start();
    }
    function cancel(): void {
        root.pending = false;
        process.heard = true;
        process.running = false;
    }
    function start(): void {
        if (process.running) return;
        root.pending = false;
        process.heard = false;
        process.command = [root.center.helper].concat(root.words, ["--json"]);
        process.running = true;
    }
    function listen(text: string): void {
        if (process.heard) return;
        process.heard = true;
        let answer = null;
        try { answer = JSON.parse(text); } catch (_) {}
        root.answered(typeof answer?.ok === "boolean" ? answer
            : { ok: false, data: null, error: { code: "failed", message: qsTr("El Centro no pudo leer la respuesta"), next: null } });
    }

    visible: false
    // startup inventory: cortetsu:center-task (user action only)
    Process {
        id: process
        property bool heard: true
        stdout: StdioCollector { onStreamFinished: root.listen(text) }
        onRunningChanged: {
            if (running) return;
            if (root.pending) Qt.callLater(root.start);
            // It could not even start: no output will ever come.
            else if (!heard) silence.restart();
        }
    }
    Timer { id: silence; interval: 300; onTriggered: if (!process.running) root.listen("") }
}
