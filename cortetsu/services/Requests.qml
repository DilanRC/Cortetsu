pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io

// First-party HTTP boundary for services that need small JSON requests.
// Each request is an isolated curl process with a bounded timeout and no
// shared mutable response state. Callers receive the upstream-compatible
// success/error callback contract and never own process lifecycle. A caller
// that supersedes its own requests cancels them by `group`: the curl process
// is stopped and neither callback runs.
Singleton {
    id: root

    property list<QtObject> pending: []

    function commandFor(url: string, headers: var): list<string> {
        const command = ["curl", "--fail", "--silent", "--show-error", "--location", "--max-time", "20"];
        for (const [name, value] of Object.entries(headers || {}))
            command.push("--header", `${name}: ${value}`);
        command.push(url);
        return command;
    }

    function get(url, onSuccess, onError, headers = {}, group = "") {
        const request = requestComponent.createObject(root, {
            url,
            headers,
            group,
            successCallback: onSuccess,
            errorCallback: onError
        });
        pending = [...pending, request];
        request.start();
    }

    // Stops every request still running in `group` (an empty group matches
    // nothing). Neither callback runs for them; the process exit is cleaned up
    // by finish().
    function cancel(group: string): void {
        if (!group)
            return;
        for (const request of pending) {
            if (request.group === group && !request.cancelled) {
                request.cancelled = true;
                request.process.running = false;
            }
        }
    }

    function finish(request: QtObject, code: int, output: string, errorOutput: string): void {
        const ok = code === 0;
        const metadata = { statusCode: ok ? 200 : 0, headers: {} };
        const { cancelled, successCallback, errorCallback } = request;
        // Released first: a callback that throws must not keep the request.
        pending = pending.filter(item => item !== request);
        request.destroy();
        if (cancelled)
            return;
        if (ok)
            successCallback?.(output, metadata);
        else
            errorCallback?.(errorOutput || qsTr("HTTP request failed"), metadata);
    }

    Component {
        id: requestComponent

        QtObject {
            id: request
            property string url: ""
            property var headers: ({})
            property string group: ""
            property bool cancelled: false
            property var successCallback
            property var errorCallback

            property StdioCollector stdoutCollector: StdioCollector {}
            property StdioCollector stderrCollector: StdioCollector {}
            property Process process: Process {
                command: root.commandFor(request.url, request.headers)
                stdout: request.stdoutCollector
                stderr: request.stderrCollector
                onExited: code => root.finish(request, code, request.stdoutCollector.text, request.stderrCollector.text)
            }

            function start(): void { process.running = true; }
        }
    }
}
