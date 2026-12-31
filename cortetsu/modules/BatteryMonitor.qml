import QtQuick
import Quickshell
import "../services"
import "BatteryPolicy.js" as BatteryPolicy

Scope {
    id: root

    // The services this monitor reads; a test passes fakes (BatteryMonitorFixture.qml).
    property var power: CortetsuPower
    property var session: CortetsuSession
    // How a notice leaves the shell; a test records it instead of spawning notify-send.
    property var send: argv => Quickshell.execDetached(argv)

    property real lastPercentage: 100
    // The notice of this discharge has been given. It says nothing about the
    // danger being real now: only BatteryPolicy.criticalNow() does.
    property bool criticalNoticeSent: false
    // From the critical notice until the sleep is asked for or dropped: the
    // 5 s, and the live reading that ends them.
    readonly property bool sleepPending: criticalSleep.running || checking
    property bool checking: false

    // Test seams: the fixture plays the sleep that the timer would have
    // started, or the end of the 5 s.
    function stopSleepForTest(): void { dropSleep(); }
    function endWaitForTest(): void { criticalSleep.stop(); root.confirmSleep(); }

    function reading(): var {
        return { available: root.power.hasBattery, onBattery: root.power.onBattery, percent: root.power.percent };
    }

    function dropSleep(): void {
        criticalSleep.stop();
        checking = false;
    }

    function notify(title: string, message: string): void {
        root.send(["notify-send", "--app-name=Cortetsu", title, message]);
    }

    function inspect(): void {
        const now = root.reading();
        if (!now.available) {
            // The danger can no longer be seen, so nothing acts on it. The
            // next valid reading starts over, with its own notice.
            if (root.sleepPending)
                root.lostReading();
            return;
        }
        const percentage = now.percent;
        if (!now.onBattery) {
            lastPercentage = percentage;
            criticalNoticeSent = false;
            // Plugged in during the 5 s: the sleep no longer applies.
            dropSleep();
            return;
        }
        if (BatteryPolicy.crossedLowWarning(lastPercentage, percentage, CortetsuConfig.batteryLowWarningPercent))
            notify(qsTr("Batería baja"), qsTr("El nivel de batería es %1%").arg(Math.round(percentage)));
        if (!BatteryPolicy.criticalNow(now)) {
            // Corrected upwards: a new drop warns again.
            dropSleep();
            criticalNoticeSent = false;
        } else if (BatteryPolicy.criticalDue(percentage, criticalNoticeSent) && !root.session.sleepInFlight) {
            criticalNoticeSent = true;
            notify(qsTr("Batería crítica"), qsTr("El equipo se dormirá en 5 segundos para evitar la pérdida de datos"));
            // The answer cached at startup can be stale (an inhibitor that has
            // since gone away); ask again before choosing the mode.
            root.session.refreshCapabilities();
            criticalSleep.start();
        }
        lastPercentage = percentage;
    }

    function lostReading(): void {
        dropSleep();
        criticalNoticeSent = false;
        lost = true;
        notify(qsTr("No se pudo comprobar la batería"), qsTr("El equipo no se dormirá solo. Conecta el cargador"));
        retry.restart();
    }

    // The 5 s are over. What the notice saw may have changed, and the cached
    // properties outlive UPower, so the level is read again before sleeping.
    function confirmSleep(): void {
        if (!BatteryPolicy.criticalNow(root.reading())) {
            inspect();
            return;
        }
        checking = true;
        root.power.verify();
    }

    function verified(now: var): void {
        if (lost && !checking) {
            // Silent until UPower answers again; then the danger starts over.
            if (!now.available) {
                retry.restart();
                return;
            }
            lost = false;
            inspect();
            return;
        }
        if (!checking)
            return;
        checking = false;
        if (!now.available) {
            lostReading();
            return;
        }
        if (!BatteryPolicy.criticalNow(now)) {
            criticalNoticeSent = false;
            return;
        }
        // One sleep at a time: an earlier request still without an answer is
        // not repeated, nor answered with another mode.
        if (root.session.sleepInFlight)
            return;
        if (root.session.hibernate())
            notify(qsTr("Batería crítica"), qsTr("Hibernación solicitada"));
        else if (root.session.suspend())
            notify(qsTr("Batería crítica"), qsTr("Este equipo no puede hibernar. Suspensión solicitada"));
        else
            notify(qsTr("Batería crítica"), qsTr("No se puede hibernar ni suspender. Conecta el cargador"));
    }

    // After a lost reading: UPower may be back without any property changing.
    property bool lost: false
    Timer {
        id: retry
        interval: 30000
        onTriggered: root.power.verify()
    }

    Connections {
        target: root.power
        function onOnBatteryChanged(): void { root.inspect(); }
        function onReadyChanged(): void { root.inspect(); }
        function onPercentChanged(): void { root.inspect(); }
        function onHasBatteryChanged(): void { root.inspect(); }
        function onVerified(reading: var): void { root.verified(reading); }
    }
    // A suspend caused by the critical notice leaves the flag set; waking
    // still critical on battery must warn and sleep again.
    Connections {
        target: root.session
        function onResumed(): void {
            // A sleep still pending coalesces repeated signals into one notice.
            if (!root.sleepPending)
                root.criticalNoticeSent = false;
            root.inspect();
        }
        // logind refused, or never started to sleep. No other mode is tried.
        function onSleepFailed(mode: string): void {
            if (root.criticalNoticeSent)
                root.notify(qsTr("Batería crítica"), qsTr("El equipo no pudo dormirse. Conecta el cargador"));
        }
    }
    Connections {
        target: CortetsuConfig
        function onBatteryLowWarningPercentChanged(): void { root.inspect(); }
    }
    // startup inventory: cortetsu:battery-notification
    Component.onCompleted: root.inspect()
    // The notice names the mode that was asked for: CortetsuSession.hibernate()
    // through `session`, or suspend when logind cannot hibernate.
    // startup inventory: cortetsu:battery-sleep
    Timer {
        id: criticalSleep
        interval: 5000
        onTriggered: root.confirmSleep()
    }
}
