import QtQuick
import Quickshell
import Quickshell.Io
import "modules/alarm"

// Runs as the shell.qml of a composed runtime (Quickshell registers singletons
// only inside the config folder), set up by test-alarm-service.py. Drives the
// real Alarm singleton and its daemon against files in a private HOME and
// prints ALARM_PASS or ALARM_FAIL. Every step waits at most 5 s for its result.
ShellRoot {
    id: shell

    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME")}/cortetsu`
    property int step: 0
    property bool acted: false
    property real deadline: 0
    property var log: []
    property int addedId: 0

    // An alarm whose time (this minute or the one before) is due now.
    function dueFile(): string {
        const now = Date.now();
        const at = new Date(now - 30000);
        const time = `${String(at.getHours()).padStart(2, "0")}:${String(at.getMinutes()).padStart(2, "0")}`;
        return JSON.stringify({ alarms: [{ id: 9, time: time, days: [1, 2, 3, 4, 5, 6, 7], label: "Tren", enabled: true, armedAt: now / 1000 - 150 }] });
    }

    function byId(id: int): var {
        return Alarm.alarms.find(a => a.id === id);
    }

    // [name, action, condition]
    readonly property var steps: [
        ["the state file is read and the daemon settles it", () => {},
            () => Alarm.alarms.length === 1 && Alarm.indicator === "07:00" && Alarm.ringing.length === 0],
        ["add goes through the helper", () => Alarm.add("08:15", "lun,vie", "Gimnasio"),
            () => Alarm.alarms.length === 2 && Alarm.error === "" && Alarm.alarms[1].label === "Gimnasio"
                && Alarm.alarms[1].days.join() === "1,5"],
        ["a rejected alarm says why and adds nothing", () => Alarm.add("25:00", "", ""),
            () => Alarm.error.indexOf("HH:MM") >= 0 && Alarm.alarms.length === 2],
        ["the next command clears the message", () => Alarm.add("06:00", "una vez", ""),
            () => Alarm.alarms.length === 3 && Alarm.error === "" && Alarm.alarms[0].time === "06:00" && Alarm.alarms[0].days.length === 0],
        ["disable turns an alarm off", () => Alarm.setEnabled(Alarm.alarms[0].id, false),
            () => Alarm.alarms[0].enabled === false && Alarm.alarms[0].nextFire === 0],
        ["remove deletes it", () => Alarm.remove(Alarm.alarms[0].id),
            () => Alarm.alarms.length === 2 && Alarm.alarms[0].time === "07:00"],
        ["a due alarm rings", () => { dueWriter.setText(shell.dueFile()); Alarm.run(["list"]); },
            () => Alarm.ringing.length === 1 && Alarm.ringing[0].label === "Tren" && Alarm.nextAlarm !== null],
        ["snooze quiets it and keeps it waiting", () => Alarm.snooze(),
            () => Alarm.ringing.length === 0 && shell.byId(9) !== undefined && shell.byId(9).snoozeUntil > 0 && shell.byId(9).nextFire === shell.byId(9).snoozeUntil],
        ["snooze with nothing ringing says so", () => Alarm.snooze(),
            () => Alarm.error.indexOf("ninguna alarma") >= 0],
        ["dismiss is not an error", () => Alarm.dismiss(),
            () => Alarm.error === "" && Alarm.ringing.length === 0]
    ]

    FileView { id: dueWriter; path: `${shell.stateDir}/alarms.json`; printErrors: false }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (shell.step >= shell.steps.length) {
                stop();
                console.log("ALARM_PASS " + shell.log.join(" | "));
                Qt.quit();
                return;
            }
            const [name, action, condition] = shell.steps[shell.step];
            if (!shell.acted) {
                shell.acted = true;
                shell.deadline = Date.now() + 5000;
                action();
                return;
            }
            if (condition()) {
                shell.log = shell.log.concat([`ok ${name}`]);
                shell.step += 1;
                shell.acted = false;
            } else if (Date.now() >= shell.deadline) {
                stop();
                console.error(`ALARM_FAIL ${name}: alarms=${JSON.stringify(Alarm.alarms)} ringing=${Alarm.ringing.length} error=${Alarm.error}`);
                Qt.quit();
            }
        }
    }
}
