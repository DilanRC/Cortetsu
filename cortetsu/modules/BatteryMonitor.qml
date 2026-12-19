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
    property bool criticalNoticeSent: false
    // The 5 s between the critical notice and the sleep.
    readonly property bool sleepPending: criticalSleep.running

    // Test seam: the fixture plays the sleep that the timer would have started.
    function stopSleepForTest(): void { criticalSleep.stop(); }

    function notify(title: string, message: string): void {
        root.send(["notify-send", "--app-name=Cortetsu", title, message]);
    }

    function inspect(): void {
        if (!root.power.hasBattery)
            return;
        const percentage = root.power.percent;
        if (!root.power.onBattery) {
            lastPercentage = percentage;
            criticalNoticeSent = false;
            // Plugged in during the 5 s: the sleep no longer applies.
            criticalSleep.stop();
            return;
        }
        if (BatteryPolicy.crossedLowWarning(lastPercentage, percentage, CortetsuConfig.batteryLowWarningPercent))
            notify(qsTr("Batería baja"), qsTr("El nivel de batería es %1%").arg(Math.round(percentage)));
        if (BatteryPolicy.criticalDue(percentage, criticalNoticeSent)) {
            criticalNoticeSent = true;
            notify(qsTr("Batería crítica"), qsTr("El equipo se dormirá en 5 segundos para evitar la pérdida de datos"));
            // The answer cached at startup can be stale (an inhibitor that has
            // since gone away); ask again before choosing the mode.
            root.session.refreshCapabilities();
            criticalSleep.start();
        }
        lastPercentage = percentage;
    }

    Connections {
        target: root.power
        function onOnBatteryChanged(): void { root.inspect(); }
        function onReadyChanged(): void { root.inspect(); }
        function onPercentChanged(): void { root.inspect(); }
    }
    // A suspend caused by the critical notice leaves the flag set; waking
    // still critical on battery must warn and sleep again.
    Connections {
        target: root.session
        function onResumed(): void {
            // A sleep still pending coalesces repeated signals into one notice.
            if (!criticalSleep.running)
                root.criticalNoticeSent = false;
            root.inspect();
        }
    }
    Connections {
        target: CortetsuConfig
        function onBatteryLowWarningPercentChanged(): void { root.inspect(); }
    }
    // startup inventory: cortetsu:battery-notification
    Component.onCompleted: root.inspect()
    // The notice names the mode that actually runs: CortetsuSession.hibernate()
    // through `session`, or suspend when logind cannot hibernate.
    // startup inventory: cortetsu:battery-sleep
    Timer {
        id: criticalSleep
        interval: 5000
        onTriggered: {
            if (root.session.hibernate())
                root.notify(qsTr("Batería crítica"), qsTr("Hibernando"));
            else if (root.session.suspend())
                root.notify(qsTr("Batería crítica"), qsTr("Este equipo no puede hibernar; suspendiendo"));
            else
                root.notify(qsTr("Batería crítica"), qsTr("No se puede hibernar ni suspender. Conecta el cargador"));
        }
    }
}
