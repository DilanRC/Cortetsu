import QtQuick
import QtTest
import "../../../modules/hardware/ServiceState.js" as ServiceState

TestCase {
    name: "ServiceState"

    function test_states_data() {
        return [
            { tag: "running", status: { service: { known: true, active: true } }, expected: "running" },
            { tag: "enabled but stopped", status: { service: { known: true, active: false }, config: { enabled: true } }, expected: "stopped" },
            { tag: "off", status: { service: { known: true, active: false }, config: { enabled: false } }, expected: "off" },
            { tag: "query failed", status: { service: { known: false, active: false }, config: { enabled: true } }, expected: "unknown" },
            { tag: "no status yet", status: {}, expected: "unknown" },
            { tag: "helper from before known existed", status: { service: { active: true } }, expected: "running" }
        ];
    }

    function test_states(data) {
        compare(ServiceState.of(data.status), data.expected);
    }
}
