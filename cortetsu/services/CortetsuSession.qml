pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    signal aboutToSleep
    signal resumed
    // A requested sleep did not happen: logind refused it, or it gave no sign
    // of starting within `sleepAnswerMs`.
    signal sleepFailed(mode: string)
    // logind's LidClosed changed (the lid moved, or the dock state did).
    signal lidChanged

    // logind's answer per sleep mode: yes, no, challenge, inhibited or na.
    // "" is unknown (not probed yet, or the probe failed); requests are then
    // allowed and logind has the last word.
    readonly property string canSuspend: suspendProbe.answer

    readonly property var modes: ({
        suspend: { probe: suspendProbe, verb: "suspend" },
        hibernate: { probe: hibernateProbe, verb: "hibernate" },
        suspendThenHibernate: { probe: suspendThenHibernateProbe, verb: "suspend-then-hibernate" }
    })

    function answer(mode: string): string {
        return modes[mode]?.probe.answer ?? "na";
    }

    function available(mode: string): bool {
        const value = answer(mode);
        return value === "" || value === "yes" || value === "challenge";
    }

    // Why a mode cannot be requested, in words a menu can show.
    function reason(mode: string): string {
        const value = answer(mode);
        if (value === "inhibited")
            return qsTr("Un programa lo está impidiendo");
        if (value === "na")
            return qsTr("No disponible en este equipo");
        if (value === "no")
            return qsTr("No permitido para este usuario");
        return "";
    }

    // What is known of the sleep last asked for. Asking is not sleeping:
    //   ""           nothing pending
    //   "requested"  sent to logind, no evidence yet
    //   "preparing"  logind announced it (PrepareForSleep true)
    // It returns to "" when the equipment wakes, logind refuses or the wait
    // ends. Meanwhile a second request is not sent.
    property string sleepState: ""
    property string sleepMode: ""
    readonly property bool sleepInFlight: sleepState !== ""
    // Longer than the 5 s logind gives its delay inhibitors.
    property int sleepAnswerMs: 30000

    // Asks for exactly the mode named; nothing falls back to another mode
    // behind the caller's back. Returns false when logind said it would refuse
    // or while another sleep is on its way.
    function request(mode: string): bool {
        if (!modes[mode] || !available(mode) || sleepInFlight)
            return false;
        sleepMode = mode;
        sleepState = "requested";
        sleepCall.command = sleepCommand(modes[mode].verb);
        sleepCall.running = true;
        sleepAnswer.restart();
        return true;
    }

    // Test seam: a fixture answers for logind.
    property var sleepCommand: verb => ["systemctl", verb]

    function sleepEnded(failed: bool): void {
        const mode = sleepMode;
        sleepAnswer.stop();
        sleepState = "";
        sleepMode = "";
        if (failed)
            sleepFailed(mode);
    }

    // PrepareForSleep, whoever asked for the sleep.
    function prepareForSleep(starting: bool): void {
        if (starting) {
            // Still counted: a wake that is never announced must not leave
            // every later sleep refused. The timer does not run while asleep.
            sleepAnswer.restart();
            sleepState = "preparing";
            aboutToSleep();
        } else {
            sleepEnded(false);
            resumed();
            refreshCapabilities();
        }
    }

    // startup inventory: cortetsu:session-sleep-request
    Process {
        id: sleepCall
        // 0 is logind taking the request, not the equipment asleep.
        onExited: code => {
            if (code !== 0 && root.sleepState === "requested")
                root.sleepEnded(true);
        }
    }

    Timer {
        id: sleepAnswer
        interval: root.sleepAnswerMs
        onTriggered: root.sleepEnded(root.sleepState === "requested")
    }

    // What the lid does, read from logind and nothing else. Every value is null
    // until a read succeeds, and again whenever one fails or does not answer:
    // a value that was not read is never shown. "" is a read value (the
    // variant that inherits). HandleLidSwitch* are the policy; LidClosed and
    // Docked are the state now; inhibitors is [{what, who, why, mode}].
    property var lidAction: null
    property var lidActionExternalPower: null
    property var lidActionDocked: null
    property var lidClosed: null
    property var docked: null
    property var inhibitors: null
    // Longer than busctl's own 3 s, so a silent bus is cut here.
    property int lidReadTimeoutMs: 6000

    readonly property var lidActionNames: ({
        ignore: qsTr("No hace nada"),
        suspend: qsTr("Suspende"),
        hibernate: qsTr("Hiberna"),
        "hybrid-sleep": qsTr("Suspensión híbrida"),
        "suspend-then-hibernate": qsTr("Suspende y luego hiberna"),
        lock: qsTr("Bloquea la sesión"),
        poweroff: qsTr("Apaga el equipo"),
        reboot: qsTr("Reinicia el equipo"),
        halt: qsTr("Detiene el equipo"),
        kexec: qsTr("Reinicia con kexec")
    })

    // A policy value as words; null (not read) is «Desconocido», an action
    // this table does not know is shown as logind spelled it.
    function lidActionLabel(value: var): string {
        if (value === null || value === undefined)
            return qsTr("Desconocido");
        return lidActionNames[value] ?? value;
    }

    function forgetLid(): void {
        lidAction = lidActionExternalPower = lidActionDocked = null;
        lidClosed = docked = null;
        inhibitors = null;
    }

    function readLid(text: string): void {
        let all = null;
        try {
            all = JSON.parse(text).data[0];
        } catch (error) {
            // Not an answer: everything stays unknown.
        }
        const typed = (key, type) => {
            const entry = all?.[key];
            return entry && entry.type === type && typeof entry.data === (type === "b" ? "boolean" : "string") ? entry.data : null;
        };
        lidAction = typed("HandleLidSwitch", "s");
        lidActionExternalPower = typed("HandleLidSwitchExternalPower", "s");
        lidActionDocked = typed("HandleLidSwitchDocked", "s");
        lidClosed = typed("LidClosed", "b");
        docked = typed("Docked", "b");
    }

    function readInhibitors(text: string): void {
        let list = null;
        try {
            const rows = JSON.parse(text).data[0];
            if (Array.isArray(rows) && rows.every(row => Array.isArray(row) && row.length >= 4))
                list = rows.map(row => ({ what: String(row[0]), who: String(row[1]), why: String(row[2]), mode: String(row[3]) }));
        } catch (error) {
            // Not an answer: unknown, not «none».
        }
        inhibitors = list;
    }

    // Read only when something shows it (Ajustes › Energía) and when the lid moves.
    function refreshLid(): void {
        if (!lidProbe.running)
            lidProbe.running = true;
        if (!inhibitorProbe.running)
            inhibitorProbe.running = true;
        lidDeadline.restart();
    }

    function suspend(): bool { return request("suspend"); }
    function hibernate(): bool { return request("hibernate"); }

    function refreshCapabilities(): void {
        for (const probe of [suspendProbe, hibernateProbe, suspendThenHibernateProbe])
            if (!probe.running)
                probe.running = true;
    }

    // startup inventory: cortetsu:session-sleep-capability
    component CapabilityProbe: Process {
        id: probe
        required property string method
        property string answer: ""
        command: ["busctl", "--timeout=3", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", method]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            // A failed or garbled probe leaves the previous answer in place.
            onStreamFinished: {
                const match = /^s "(\w+)"/.exec(text.trim());
                if (match)
                    probe.answer = match[1];
            }
        }
    }

    CapabilityProbe { id: suspendProbe; method: "CanSuspend" }
    CapabilityProbe { id: hibernateProbe; method: "CanHibernate" }
    CapabilityProbe { id: suspendThenHibernateProbe; method: "CanSuspendThenHibernate" }

    // startup inventory: cortetsu:session-lid-status
    Process {
        id: lidProbe
        command: ["busctl", "--timeout=3", "--json=short", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.DBus.Properties", "GetAll", "s", "org.freedesktop.login1.Manager"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: root.readLid(text)
        }
    }

    // startup inventory: cortetsu:session-lid-inhibitors
    Process {
        id: inhibitorProbe
        command: ["busctl", "--timeout=3", "--json=short", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "ListInhibitors"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: root.readInhibitors(text)
        }
    }

    // A bus that never answers must not leave the last reading on screen.
    // Started with them and not bound to them: while the shell closes they can
    // go first, and the binding would then have no value.
    Timer {
        id: lidDeadline
        interval: root.lidReadTimeoutMs
        onTriggered: {
            if (!lidProbe.running && !inhibitorProbe.running)
                return;
            lidProbe.running = false;
            inhibitorProbe.running = false;
            root.forgetLid();
        }
    }

    // startup inventory: cortetsu:session-sleep-monitor
    Process {
        id: monitor
        command: ["dbus-monitor", "--system", "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("boolean true"))
                    root.prepareForSleep(true);
                else if (line.includes("boolean false"))
                    root.prepareForSleep(false);
            }
        }
        onExited: restart.running = true
        Component.onCompleted: running = true
    }

    Timer {
        id: restart
        interval: 1000
        onTriggered: monitor.running = true
    }

    // Its own watcher: PropertiesChanged prints "boolean true" for values that
    // have nothing to do with sleeping, and the sleep monitor above reads that
    // very text as «about to sleep».
    // startup inventory: cortetsu:session-lid-monitor
    Process {
        id: lidMonitor
        command: ["dbus-monitor", "--system",
            "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',path='/org/freedesktop/login1'"]
        stdout: SplitParser {
            // The changed names come one per line: string "LidClosed".
            onRead: line => {
                if (line.includes('string "LidClosed"'))
                    root.lidChanged();
            }
        }
        onExited: lidRestart.running = true
        Component.onCompleted: running = true
    }

    Timer {
        id: lidRestart
        interval: 1000
        onTriggered: lidMonitor.running = true
    }

    Component.onCompleted: refreshCapabilities()
}
