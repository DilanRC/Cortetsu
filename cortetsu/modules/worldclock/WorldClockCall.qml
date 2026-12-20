import QtQuick
import Quickshell.Io

// One helper command that never overlaps itself: a request made while the
// previous one runs waits, and then runs once with the latest arguments.
QtObject {
    id: call

    required property string helperPath
    // Receives the helper's stdout once the command ends.
    signal finished(string text)

    property var pending: null
    readonly property bool running: process.running

    function request(args: var): void {
        if (args.length === 0)
            return;
        if (process.running)
            pending = args;
        else
            start(args);
    }

    function start(args: var): void {
        process.command = [call.helperPath, ...args];
        process.running = true;
    }

    property Process process: Process {
        stdout: StdioCollector {
            onStreamFinished: call.finished(text)
        }
        onExited: {
            if (call.pending !== null) {
                const next = call.pending;
                call.pending = null;
                call.start(next);
            }
        }
    }
}
