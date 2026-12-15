pragma Singleton

import QtQuick
import Quickshell.Io

// Calculator of the launcher (">calc expresión"): one `qalc` run per settled
// expression. Same contract as Files.qml: an answer for an expression the
// user has already left is dropped.
QtObject {
    id: root

    property string expression: ""
    property string result: ""
    property bool failed: false

    function update(text: string): void {
        const next = text.trim();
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
        // qalc can read and write files and call programs from an expression;
        // as-you-type evaluation never passes those on.
        if (/\b(command|export|load|save|plot)\b/i.test(root.expression)) {
            root.failed = true;
            root.result = qsTr("Esa función no se evalúa aquí");
            return;
        }
        calc.command = ["qalc", "-t", "-m", "3000", "--", root.expression];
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
