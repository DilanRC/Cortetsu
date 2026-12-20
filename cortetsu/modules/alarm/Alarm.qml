pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "AlarmModel.js" as Model

// The shell side of the alarms, one instance for the whole shell:
// - the state, read from the file cortetsu-alarm writes (the helper owns the
//   clock, the repetition and every transition; nothing here recomputes one);
// - the commands of the Calendar card;
// - the daemon. It also announces a ringing alarm through the notification
//   server (with Posponer and Descartar), so there is no toast to draw here.
QtObject {
    id: root

    property var state: ({})
    readonly property var alarms: Model.alarms(state)
    readonly property var ringing: Model.ringing(state)
    readonly property var missed: Model.missed(state)
    readonly property var nextAlarm: Model.nextAlarm(state)
    readonly property string indicator: Model.indicator(state)
    readonly property bool busy: command.running
    // Why the last command was rejected, in the user's language; empty after
    // any command that worked. The helper validates (one parser).
    property string error: ""

    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu`
    readonly property string helperPath: `${Quickshell.env("HOME")}/.local/bin/cortetsu-alarm`

    function parse(text: string): var {
        try {
            const value = JSON.parse(text);
            return value && typeof value === "object" && !Array.isArray(value) ? value : null;
        } catch (_) {
            return null;
        }
    }

    // A click while the previous command runs is dropped: the state it acts
    // on is about to change.
    function run(args: var): void {
        if (command.running)
            return;
        command.command = [helperPath, ...args];
        command.running = true;
    }

    function add(time: string, days: string, label: string): void {
        run(Model.addArguments(time, days, label));
    }

    function remove(id: int): void {
        run(["remove", String(id)]);
    }

    function setEnabled(id: int, on: bool): void {
        run([on ? "enable" : "disable", String(id)]);
    }

    function snooze(): void {
        run(["snooze"]);
    }

    function dismiss(): void {
        run(["dismiss"]);
    }

    property FileView stateFile: FileView {
        path: `${root.stateDir}/alarms.json`
        watchChanges: true
        printErrors: false
        onLoaded: root.state = root.parse(text()) ?? {}
        onLoadFailed: root.state = ({})
        onFileChanged: reload()
    }

    property Process command: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const next = root.parse(text.trim());
                if (next)
                    root.state = next;
            }
        }
        // The error is read when stderr closes, not at exit: the two can
        // arrive in either order and the message would be empty.
        stderr: StdioCollector {
            onStreamFinished: root.error = text.trim()
        }
        onExited: root.stateFile.reload()
    }

    // The daemon is meant to run for the whole session. If it exits (a crash,
    // or it lost the lock for good) it is started again a few times, two
    // seconds apart; staying up for a minute forgets the count.
    property int restarts: 0
    // startup inventory: cortetsu:alarm
    property Process alarmOwner: Process {
        command: [root.helperPath, "daemon"]
        running: true
        onStarted: stable.restart()
        onExited: {
            stable.stop();
            if (root.restarts < 5) {
                root.restarts += 1;
                restart.start();
            }
        }
    }
    property Timer restart: Timer {
        interval: 2000
        onTriggered: root.alarmOwner.running = true
    }
    property Timer stable: Timer {
        interval: 60000
        onTriggered: root.restarts = 0
    }
}
