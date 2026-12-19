//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-battery-fixture
//@ pragma Env XDG_STATE_HOME=/nonexistent/cortetsu-battery-state
import QtQuick
import Quickshell
import "modules"

// 4.0 F4 I-2: the real BatteryMonitor with fake power and session services.
// After a suspend caused by the critical notice, resuming at 3% or less on
// battery warns and arms the 5 s sleep again; a repeated resume while the
// sleep is pending does not warn twice; plugging the charger in cancels it.
// Nothing is spawned: notices are recorded and the 5 s timer is never awaited.
ShellRoot {
    QtObject {
        id: power
        property bool ready: true
        property bool hasBattery: true
        property bool onBattery: true
        property real percent: 50
    }
    QtObject {
        id: session
        signal resumed
        property int refreshes: 0
        function refreshCapabilities(): void { refreshes++; }
        function hibernate(): bool { return true; }
        function suspend(): bool { return true; }
    }
    property var sent: []
    BatteryMonitor {
        id: monitor
        power: power
        session: session
        send: argv => sent.push(argv[argv.length - 2])
    }

    Timer {
        interval: 10
        running: true
        onTriggered: {
            const fail = msg => { console.error(`BATTERY_MONITOR_FAIL ${msg}`); Qt.quit(); };
            const critical = () => sent.filter(title => title === "Batería crítica").length;

            power.percent = 3;
            if (critical() !== 1 || !monitor.sleepPending)
                return fail(`crossing 3%: notices=${critical()} pending=${monitor.sleepPending}`);
            // The sleep ran and the machine woke still at 3% on battery.
            monitor.stopSleepForTest();
            session.resumed();
            if (critical() !== 2 || !monitor.sleepPending)
                return fail(`resume at 3%: notices=${critical()} pending=${monitor.sleepPending}`);
            session.resumed();
            session.resumed();
            if (critical() !== 2)
                return fail(`repeated resume with the sleep pending: notices=${critical()}`);
            power.onBattery = false;
            if (monitor.sleepPending)
                return fail("the charger did not cancel the pending sleep");
            session.resumed();
            if (critical() !== 2)
                return fail(`resume on the charger warned: ${critical()}`);
            power.onBattery = true;
            if (critical() !== 3 || !monitor.sleepPending)
                return fail(`back on battery at 3%: notices=${critical()} pending=${monitor.sleepPending}`);
            monitor.stopSleepForTest();
            power.percent = 40;
            session.resumed();
            if (critical() !== 3)
                return fail(`resume at 40% warned: ${critical()}`);
            power.percent = -1;
            session.resumed();
            if (critical() !== 3)
                return fail(`unreadable level warned: ${critical()}`);
            console.log("BATTERY_MONITOR_PASS");
            Qt.quit();
        }
    }
}
