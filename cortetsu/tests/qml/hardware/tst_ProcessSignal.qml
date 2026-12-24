import QtQuick
import QtTest
import "../../../modules/hardware/ProcessSignal.js" as ProcessSignal

TestCase {
    name: "ProcessSignal"

    function test_outcome_comes_from_the_probe() {
        compare(ProcessSignal.outcome(0, '{"pid":42,"signal":"TERM","outcome":"sent"}\n'), "sent");
        compare(ProcessSignal.outcome(0, '{"outcome":"denied"}'), "denied");
        compare(ProcessSignal.outcome(0, '{"outcome":"gone"}'), "gone");
        compare(ProcessSignal.outcome(0, '{"outcome":"replaced"}'), "replaced");
        compare(ProcessSignal.outcome(0, '{"outcome":"unavailable"}'), "unavailable");
        compare(ProcessSignal.outcome(0, '{"outcome":"refused"}'), "refused");
    }

    function test_anything_else_is_a_failure() {
        compare(ProcessSignal.outcome(0, '{"outcome":"failed"}'), "failed");
        compare(ProcessSignal.outcome(0, '{"outcome":"bogus"}'), "failed");
        compare(ProcessSignal.outcome(0, "not json"), "failed");
        compare(ProcessSignal.outcome(0, "null"), "failed");
        compare(ProcessSignal.outcome(2, '{"outcome":"sent"}'), "failed");
        compare(ProcessSignal.outcome(-1, null), "failed");
    }
}
