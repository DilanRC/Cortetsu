import QtQuick
import QtTest
import "../../../modules/BatteryPolicy.js" as BatteryPolicy

// The pure decisions. How BatteryMonitor wires them to resume and the
// charger is in cortetsu/BatteryMonitorFixture.qml.
TestCase {
    name: "BatteryPolicy"

    function test_low_warning_crossing() {
        verify(BatteryPolicy.crossedLowWarning(11, 10, 10));
        verify(!BatteryPolicy.crossedLowWarning(10, 8, 10));
        verify(!BatteryPolicy.crossedLowWarning(NaN, 10, 10));
    }

    function test_critical_is_due_once_at_the_threshold() {
        verify(BatteryPolicy.criticalDue(3, false));
        verify(BatteryPolicy.criticalDue(1, false));
        verify(BatteryPolicy.criticalDue(0, false));
        verify(!BatteryPolicy.criticalDue(4, false));
        verify(!BatteryPolicy.criticalDue(3, true), "already announced");
        verify(!BatteryPolicy.criticalDue(-1, false), "unreadable level");
        verify(!BatteryPolicy.criticalDue(NaN, false));
    }
}
