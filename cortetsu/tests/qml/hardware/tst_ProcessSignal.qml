import QtQuick
import QtTest
import "../../../modules/hardware/ProcessSignal.js" as ProcessSignal

// Strings captured from util-linux kill with LC_ALL=C.
TestCase {
    name: "ProcessSignal"

    function test_outcomes() {
        compare(ProcessSignal.outcome(0, ""), "sent");
        compare(ProcessSignal.outcome(1, "kill: sending signal to 1 failed: Operation not permitted\n"), "denied");
        compare(ProcessSignal.outcome(1, "kill: sending signal to 999999 failed: No such process\n"), "gone");
        compare(ProcessSignal.outcome(1, ""), "failed");
        compare(ProcessSignal.outcome(-1, null), "failed");
        compare(ProcessSignal.outcome(1, "Operación no permitida"), "failed");
    }
}
