pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../.."
import "CalcHistory.js" as History

// Calculator of the launcher (">calc expresión"): one `qalc` run per settled
// expression. Same contract as Files.qml: an answer for an expression the
// user has already left is dropped.
QtObject {
    id: root

    property string expression: ""
    property string result: ""
    property bool failed: false

    // History of copied results: runtime state, so it lives in the state
    // directory beside launcher-recent.json. Newest first, twenty at most
    // (the policy is CalcHistory.js); a missing or damaged file is empty.
    property var history: []
    readonly property FileView historyStore: FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/launcher-calc-history.json`
        blockLoading: false
        printErrors: false
        atomicWrites: true
        // A result copied before the file was read stays on top of it.
        onLoaded: {
            const loaded = History.parse(text());
            const early = root.history;
            root.history = early.slice().reverse().reduce((list, entry) => History.remember(list, entry.expression, entry.result), loaded);
            if (early.length > 0)
                historyStore.setText(JSON.stringify(root.history));
        }
        onLoadFailed: root.history = []
    }

    // Called when the result of the current expression is copied.
    function remember(): void {
        const next = History.remember(root.history, root.expression, root.result);
        if (next === root.history)
            return;
        root.history = next;
        historyStore.setText(JSON.stringify(next));
    }

    // Called by the launcher on every edit of the search text; outside the
    // mode there is no expression.
    function update(text: string): void {
        const prefix = `${CortetsuConfig.actionPrefix}calc `;
        const next = text.startsWith(prefix) ? text.slice(prefix.length).trim() : "";
        if (next === root.expression)
            return;
        root.expression = next;
        root.result = "";
        root.failed = false;
        if (!next) {
            settle.stop();
            return;
        }
        settle.restart();
    }

    property bool restart: false
    property string startedFor: ""

    function start(): void {
        root.startedFor = root.expression;
        // qalc has functions that run programs and write files, under
        // localised names and behind implicit multiplication, so no filter on
        // the text is enough: as-you-type evaluation runs without network,
        // session sockets or the home folder, and writes nowhere. Without
        // bwrap it does not run at all.
        const home = Quickshell.env("HOME");
        const own = [`${home}/.config/qalculate`, `${home}/.local/share/qalculate`];
        calc.command = ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc",
            "--tmpfs", "/tmp", "--tmpfs", "/run", "--tmpfs", home,
            "--ro-bind-try", own[0], own[0], "--ro-bind-try", own[1], own[1],
            "--unshare-all", "--die-with-parent", "--",
            "qalc", "-t", "-m", "3000", "--", root.expression];
        calc.running = true;
    }

    property Timer settle: Timer {
        interval: 120
        onTriggered: {
            if (calc.running) {
                root.restart = true;
                calc.signal(15);
            } else {
                root.start();
            }
        }
    }

    // startup inventory: cortetsu:launcher-calc (on query only)
    property Process calc: Process {
        stdout: StdioCollector { id: output }
        onExited: code => {
            if (root.restart) {
                root.restart = false;
                if (root.expression)
                    root.start();
                return;
            }
            if (root.startedFor !== root.expression || !root.expression)
                return;
            root.failed = code !== 0;
            root.result = code === 0 ? output.text.trim() : qsTr("La calculadora no está disponible");
        }
    }
}
