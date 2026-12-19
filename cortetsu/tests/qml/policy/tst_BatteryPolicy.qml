import QtQuick
import QtTest
import "../../../modules/BatteryPolicy.js" as BatteryPolicy

TestCase {
    name: "BatteryPolicy"

    function test_low_warning_crossing() {
        verify(BatteryPolicy.crossedLowWarning(11, 10, 10));
        verify(!BatteryPolicy.crossedLowWarning(10, 8, 10));
        verify(!BatteryPolicy.crossedLowWarning(NaN, 10, 10));
    }

    // Critical notice: once per discharge, at 3 % or less, only on battery.
    function test_critical_is_due_once_at_the_threshold() {
        verify(BatteryPolicy.criticalDue(3, true, true, false));
        verify(BatteryPolicy.criticalDue(1, true, true, false));
        verify(!BatteryPolicy.criticalDue(4, true, true, false));
        verify(!BatteryPolicy.criticalDue(3, true, true, true));
        verify(!BatteryPolicy.criticalDue(3, false, true, false));
        verify(!BatteryPolicy.criticalDue(3, true, false, false));
        verify(!BatteryPolicy.criticalDue(-1, true, true, false));
        verify(!BatteryPolicy.criticalDue(NaN, true, true, false));
    }

    // Regression: after a suspend caused by the critical notice, resuming at
    // 3 % on battery must be able to warn and sleep again.
    function test_resume_at_critical_on_battery_rearms() {
        verify(BatteryPolicy.rearmOnResume(3, true, true, false));
        verify(BatteryPolicy.rearmOnResume(2, true, true, false));
    }

    function test_resume_does_not_rearm_otherwise() {
        verify(!BatteryPolicy.rearmOnResume(3, false, true, false), "charger connected");
        verify(!BatteryPolicy.rearmOnResume(40, true, true, false), "battery recovered");
        verify(!BatteryPolicy.rearmOnResume(-1, true, true, false), "unreadable level");
        verify(!BatteryPolicy.rearmOnResume(3, true, false, false), "no battery");
        verify(!BatteryPolicy.rearmOnResume(3, true, true, true), "a sleep is already pending");
    }

    function test_a_repeated_resume_in_one_cycle_warns_once() {
        let notices = 0;
        let sent = false;
        let pending = false;
        for (let j = 0; j < 3; ++j) {
            if (BatteryPolicy.rearmOnResume(3, true, true, pending))
                sent = false;
            if (BatteryPolicy.criticalDue(3, true, true, sent)) {
                notices++;
                sent = true;
                pending = true;
            }
        }
        compare(notices, 1);
    }
}
