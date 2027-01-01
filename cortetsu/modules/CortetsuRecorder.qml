pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../utils"
import "."

Singleton {
    id: root

    readonly property bool running: state.running
    readonly property bool paused: state.paused
    // Between a press and what it does: the recorder takes a moment to start
    // and to write the file.
    property bool busy: false
    readonly property real elapsed: state.elapsed
    property list<string> startArgs: []
    // Where finished recordings land: the same rule as the native owner
    // (desktop-runtime-rs/src/recorder.rs, recordings_directory).
    readonly property string recordingsDir: {
        const home = Quickshell.env("HOME") || "";
        const saved = CortetsuConfig.screenRecordSavePath.trim();
        const expanded = saved === "~" ? home : saved.startsWith("~/") ? `${home}/${saved.slice(2)}` : saved;
        if (expanded.startsWith("/"))
            return expanded;
        const videos = Quickshell.env("XDG_VIDEOS_DIR") || `${home}/Vídeos`;
        return `${videos}/Recordings`;
    }

    function loadState(): void {
        try {
            const value = JSON.parse(stateFile.text());
            state.running = Number.isInteger(value.pid) && value.pid > 1;
            state.paused = value.paused === true;
            state.session = state.running ? `${value.pid}-${value.starttime}` : "";
            state.startedAt = state.running ? value.startedAt || "" : "";
        } catch (error) {
            state.running = false;
            state.paused = false;
            state.session = "";
            state.startedAt = "";
        }
    }

    function start(extraArgs = []): void {
        if (busy || running)
            return;
        startArgs = extraArgs;
        ask("start", ...extraArgs);
    }

    function stop(): void {
        // The one on screen: another may have begun by the time this runs.
        ask("stop", ...(state.session ? [`--session=${state.session}`] : []));
    }

    function togglePause(): void {
        ask("pause");
    }

    function ask(...args): void {
        if (busy)
            return;
        busy = true;
        action.exec(["cortetsu-record", ...args]);
    }

    QtObject {
        id: state
        property bool running: false
        property bool paused: false
        property real elapsed: 0
        property string session: ""
        property string startedAt: ""
    }

    Component.onCompleted: loadState()

    FileView {
        id: stateFile
        path: Paths.state + "/record/state.json"
        // A shortcut or the launcher may start it as well as this shell, so the
        // file says it. Watching a missing one makes Quickshell rescan the path
        // continuously: `status` creates it, once. Set and not bound: the
        // binding has no value while the shell closes.
        printErrors: false
        onLoaded: {
            watchChanges = true;
            root.loadState();
        }
        onFileChanged: reload()
        onLoadFailed: {
            watchChanges = false;
            if (!status.running)
                status.running = true;
        }
    }

    Process {
        id: action
        // Not on `exited`: a helper that cannot start only stops running.
        onRunningChanged: {
            if (running)
                return;
            stateFile.reload();
            root.busy = false;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running
        onTriggered: {
            if (!root.busy)
                status.running = true;
            if (state.startedAt)
                state.elapsed = Math.max(0, (Date.now() - Date.parse(state.startedAt)) / 1000);
        }
    }

    // startup inventory: cortetsu:recorder-status (conditional on active recording)
    Process {
        id: status
        command: ["cortetsu-record", "status"]
        onExited: code => {
            if (!stateFile.loaded)
                stateFile.reload();
            else if (code !== 0 && root.running && !root.busy)
                // It ended on its own: keep what it wrote, or say why not.
                root.stop();
        }
    }
}
