//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-battery-fixture
//@ pragma Env XDG_STATE_HOME=/nonexistent/cortetsu-battery-state
import QtQuick
import Quickshell
import "modules"

// 4.0 F4 I-2: the real BatteryMonitor with fake power and session services.
// After a suspend caused by the critical notice, resuming at 3% or less on
// battery warns and arms the 5 s sleep again; a repeated resume while the
// sleep is pending does not warn twice; plugging the charger in cancels it.
// 7.0 P01, cases C01-C08: at the end of the 5 s the level is read again, and
// only a live reading that is still critical asks for one sleep. The rule is
// the number of requests, not of inspections.
// Nothing is spawned: notices are recorded and the 5 s timer is never awaited.
ShellRoot {
    QtObject {
        id: power
        property bool ready: true
        property bool hasBattery: true
        property bool onBattery: true
        property real percent: 50
        // What UPower answers to a live read; null follows the properties.
        property var live: null
        signal verified(reading: var)
        property bool late: false
        function verify(): void { if (!late) verified(live ?? { available: hasBattery, onBattery, percent }); }
    }
    QtObject {
        id: session
        signal resumed
        signal sleepFailed(mode: string)
        property bool sleepInFlight: false
        property bool canHibernate: true
        property var requests: []
        property int refreshes: 0
        function refreshCapabilities(): void { refreshes++; }
        function ask(mode: string): bool {
            if (sleepInFlight || (mode === "hibernate" && !canHibernate))
                return false;
            requests = requests.concat([mode]);
            sleepInFlight = true;
            return true;
        }
        function hibernate(): bool { return ask("hibernate"); }
        function suspend(): bool { return ask("suspend"); }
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

            // Each case starts at 3% on battery with the notice given and the
            // 5 s running, changes something and lets them end.
            const failed = [];
            const arm = () => {
                power.live = null; power.onBattery = false; power.hasBattery = true; power.percent = 50; power.onBattery = true;
                session.sleepInFlight = false; session.canHibernate = true; session.requests = [];
                power.percent = 3;
                if (!monitor.sleepPending) failed.push("not armed");
            };
            const check = (name, change, expected) => {
                arm();
                change();
                if (monitor.sleepPending)
                    monitor.endWaitForTest();
                if (session.requests.join() !== expected)
                    failed.push(`${name}: «${session.requests.join()}», expected «${expected}»`);
            };
            const lose = () => { power.percent = -1; power.hasBattery = false; };
            check("C01 nothing changed", () => {}, "hibernate");
            check("C01 not twice in one discharge", () => { monitor.endWaitForTest(); session.sleepInFlight = false; power.percent = 2; }, "hibernate");
            check("C01 cannot hibernate", () => session.canHibernate = false, "suspend");
            check("C02 charger", () => power.onBattery = false, "");
            check("C03 reading lost", lose, "");
            check("C04 corrected to 5%", () => power.percent = 5, "");
            check("C04 and down again to 3%", () => { power.percent = 5; power.percent = 3; }, "hibernate");
            check("C05 charger, then lost", () => { power.onBattery = false; lose(); }, "");
            check("C05 lost, then charger", () => { lose(); power.onBattery = false; }, "");
            check("C06 UPower gone, cached 3%", () => power.live = { available: false, onBattery: false, percent: -1 }, "");
            check("C06 live level is 5%", () => power.live = { available: true, onBattery: true, percent: 5 }, "");
            check("C06 live says charger", () => power.live = { available: true, onBattery: false, percent: 3 }, "");
            check("C07 two resumes", () => { session.resumed(); session.resumed(); }, "hibernate");
            check("C08 one still in flight", () => session.sleepInFlight = true, "");
            // The answer of the UPower that left arrives when another one is
            // there: it is nobody's answer, and the danger starts over.
            arm();
            power.late = true;
            monitor.endWaitForTest();
            const old = { available: true, onBattery: true, percent: 3 };
            lose();
            power.hasBattery = true;
            power.percent = 5;
            power.verified(old);
            if (session.requests.length > 0 || monitor.sleepPending)
                failed.push(`C06 late answer of the old UPower: ${session.requests} pending=${monitor.sleepPending}`);
            power.late = false;
            // After a lost reading the danger is announced again only once
            // UPower answers.
            arm();
            const before = critical();
            power.live = { available: false, onBattery: false, percent: -1 };
            monitor.endWaitForTest();
            power.verify();
            if (critical() !== before || monitor.sleepPending || !sent.includes("No se pudo comprobar la batería"))
                failed.push("an UPower still silent must not warn again");
            power.live = null;
            power.verify();
            if (critical() !== before + 1 || !monitor.sleepPending)
                failed.push("UPower back at 3% starts over");
            monitor.stopSleepForTest();
            if (failed.length > 0)
                return fail(failed.join(" | "));
            console.log("BATTERY_MONITOR_PASS");
            Qt.quit();
        }
    }
}
