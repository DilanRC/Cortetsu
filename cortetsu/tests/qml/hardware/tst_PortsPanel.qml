import QtQuick
import QtTest
import "../../../modules/hardware"

// F5 H-3: the panel with captured rows. The probe, the clipboard and the page
// jump are doubles: the panel only emits what was asked.
TestCase {
    id: testCase
    name: "HardwarePortsPanel"
    when: windowShown
    visible: true
    width: 900
    height: 700

    readonly property var web: ({ proto: "tcp", family: "ipv4", address: "127.0.0.1", port: 8080, endpoint: "127.0.0.1:8080",
        scope: "loopback", service: "http-alt", owner: "self", pid: 4242, process: "python3", start_ticks: 987654, uid: 1000 })
    readonly property var ssh: ({ proto: "tcp", family: "ipv6", address: "::", port: 22, endpoint: "[::]:22",
        scope: "all", service: "ssh", owner: "system", pid: null, process: null, uid: 0 })
    readonly property var lan: ({ proto: "tcp", family: "ipv4", address: "192.168.1.5", port: 8000, endpoint: "192.168.1.5:8000",
        scope: "specific", service: null, owner: "self", pid: 4300, process: "node", uid: 1000 })

    Component {
        id: panelComponent

        PortsPanel {
            property var requests: []
            width: 600
            availableHeight: 520
            onRefreshRequested: requests.push(["refresh"])
            onCopyRequested: text => requests.push(["copy", text])
            onProcessRequested: (pid, start) => requests.push(["process", pid, start])
            onOpenRequested: address => requests.push(["open", address])
            onStopRequested: container => requests.push(["stop", container.id])
        }
    }

    function make(props) {
        const panel = createTemporaryObject(panelComponent, testCase, props || {});
        verify(panel);
        return panel;
    }
    function child(panel, name) {
        return findChild(panel, name);
    }

    function test_loading_empty_and_error_are_three_distinct_states() {
        const panel = make({ loadState: "loading" });
        verify(child(panel, "portsState").visible);
        compare(child(panel, "portsState").kind, "loading");
        verify(!child(panel, "portsList").visible);
        panel.loadState = "ready";
        compare(child(panel, "portsState").kind, "empty");
        compare(child(panel, "portsState").title, "Nada escucha en este equipo");
        panel.loadState = "error";
        compare(child(panel, "portsState").kind, "error");
        panel.errorText = "no se pudo leer /proc/net";
        compare(child(panel, "portsState").detail, "no se pudo leer /proc/net");
        verify(!child(panel, "portsList").visible);
    }

    function test_the_first_row_is_chosen_and_the_choice_follows_the_socket() {
        const panel = make({ loadState: "ready", ports: [ssh, web, lan] });
        verify(child(panel, "portsList").visible);
        compare(panel.selectedIndex, 0);
        panel.move(1);
        compare(panel.selected.endpoint, "127.0.0.1:8080");
        // A refresh that reorders keeps the same socket chosen.
        panel.ports = [lan, web, ssh];
        compare(panel.selected.endpoint, "127.0.0.1:8080");
        // And falls to the first row only when its own socket is gone.
        panel.ports = [lan, ssh];
        compare(panel.selected.endpoint, "192.168.1.5:8000");
        panel.move(-5);
        compare(panel.selectedIndex, 0);
        panel.move(9);
        compare(panel.selectedIndex, 1);
    }

    function test_copy_sends_only_address_and_port() {
        const panel = make({ loadState: "ready", ports: [ssh, web] });
        panel.copy();
        compare(panel.requests.length, 1);
        compare(panel.requests[0][0], "copy");
        compare(panel.requests[0][1], "[::]:22");
        compare(child(panel, "portCopy").icon, "check");
        panel.ports = [];
        compare(panel.copiedKey, "");
    }

    function test_jump_only_for_my_own_process() {
        const panel = make({ loadState: "ready", ports: [ssh, web] });
        verify(!panel.canJump);
        verify(child(panel, "portJump").disabled);
        panel.jump();
        compare(panel.requests.length, 0);
        panel.move(1);
        verify(panel.canJump);
        verify(!child(panel, "portJump").disabled);
        panel.jump();
        compare(panel.requests.length, 1);
        compare(panel.requests[0][0], "process");
        compare(panel.requests[0][1], 4242);
        compare(panel.requests[0][2], 987654);
    }

    function test_keys_move_copy_jump_and_refresh() {
        const panel = make({ loadState: "ready", ports: [ssh, web] });
        const list = child(panel, "portsList");
        list.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(panel.selected.endpoint, "127.0.0.1:8080");
        keyClick(Qt.Key_K);
        compare(panel.selected.endpoint, "[::]:22");
        keyClick(Qt.Key_Return);
        compare(panel.requests.length, 0);
        keyClick(Qt.Key_J);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_C);
        keyClick(Qt.Key_A);
        compare(JSON.stringify(panel.requests), JSON.stringify([["process", 4242, 987654], ["copy", "127.0.0.1:8080"], ["refresh"]]));
    }

    function test_a_failed_refresh_keeps_the_list_and_says_so() {
        const panel = make({ loadState: "ready", ports: [ssh], stale: true });
        verify(child(panel, "portsList").visible);
        verify(child(panel, "portsStale").visible);
        panel.stale = false;
        verify(!child(panel, "portsStale").visible);
    }

    function test_the_list_never_outgrows_the_page() {
        const many = [];
        for (let i = 0; i < 60; i++)
            many.push(Object.assign({}, web, { port: 2000 + i, endpoint: `127.0.0.1:${2000 + i}` }));
        const panel = make({ loadState: "ready", ports: many, availableHeight: 400, truncated: true });
        verify(panel.height <= 400);
        verify(child(panel, "portsList").interactive);
        verify(child(panel, "portsTruncated").visible);
    }

    function test_a_container_stops_only_after_asking_twice() {
        const box = Object.assign({}, ssh, { container: { id: "abc", name: "tienda-web-1" } });
        const panel = make({ loadState: "ready", ports: [box, web] });
        const stop = child(panel, "portStop");
        verify(stop.visible && !child(panel, "portJump").visible);
        stop.clicked();
        verify(panel.armed && stop.danger);
        compare(panel.requests.length, 0);
        verify(child(panel, "portsNotice").text.indexOf("tienda-web-1") >= 0);
        // Another row is another question.
        panel.move(1);
        verify(!panel.armed);
        verify(!stop.visible && child(panel, "portJump").visible);
        panel.stop();
        panel.stop();
        compare(panel.requests.length, 0);
        panel.move(-1);
        verify(!panel.armed);
        child(panel, "portsList").forceActiveFocus();
        keyClick(Qt.Key_P);
        keyClick(Qt.Key_P);
        compare(JSON.stringify(panel.requests), JSON.stringify([["stop", "abc"]]));
        // While it stops there is nothing more to ask for.
        panel.stopping = "tienda-web-1";
        verify(stop.disabled);
        panel.stop();
        verify(!panel.armed);
    }

    function test_another_container_on_the_port_is_another_question() {
        const box = id => Object.assign({}, ssh, { container: { id, name: "tienda-web-1" } });
        const panel = make({ loadState: "ready", ports: [box("abc")] });
        panel.stop();
        verify(panel.armed);
        panel.ports = [box("def")];
        verify(!panel.armed);
        panel.stop();
        compare(panel.requests.length, 0);
        panel.stop();
        compare(JSON.stringify(panel.requests), JSON.stringify([["stop", "def"]]));
    }

    function test_open_sends_the_address_to_visit() {
        const panel = make({ loadState: "ready", ports: [web, Object.assign({}, ssh, { proto: "udp" })] });
        child(panel, "portsList").forceActiveFocus();
        keyClick(Qt.Key_O);
        compare(JSON.stringify(panel.requests), JSON.stringify([["open", "http://localhost:8080"]]));
        panel.move(1);
        verify(child(panel, "portOpen").disabled);
        panel.open();
        compare(panel.requests.length, 1);
    }
}
