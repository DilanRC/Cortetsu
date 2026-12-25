import QtQuick
import QtTest
import "../../../modules/hardware/Ports.js" as Ports

// F5 H-3: how the page reads the probe's --ports answer.
TestCase {
    name: "Ports"

    readonly property var web: ({ proto: "tcp", family: "ipv4", address: "127.0.0.1", port: 8080, endpoint: "127.0.0.1:8080",
        scope: "loopback", service: "http-alt", owner: "self", pid: 4242, process: "python3", uid: 1000 })
    readonly property var ssh: ({ proto: "tcp", family: "ipv6", address: "::", port: 22, endpoint: "[::]:22",
        scope: "all", service: "ssh", owner: "system", pid: null, process: null, uid: 0 })

    function test_a_good_list_is_ready() {
        const r = Ports.parseList(0, JSON.stringify({ ports: [web, ssh], truncated: true }) + "\n");
        compare(r.state, "ready");
        compare(r.ports.length, 2);
        verify(r.truncated);
        compare(Ports.parseList(0, '{"ports":[]}').state, "ready");
    }

    function test_anything_else_is_an_error_never_an_empty_list() {
        compare(Ports.parseList(1, '{"error":"no se pudo leer /proc/net","ports":[]}').state, "error");
        compare(Ports.parseList(1, '{"error":"x","ports":[]}').error, "x");
        compare(Ports.parseList(0, "not json").state, "error");
        compare(Ports.parseList(0, "null").state, "error");
        compare(Ports.parseList(0, '{"ports":"x"}').state, "error");
        compare(Ports.parseList(0, null).state, "error");
        compare(Ports.parseList(1, "").ports.length, 0);
    }

    function test_malformed_rows_are_dropped() {
        const r = Ports.parseList(0, JSON.stringify({ ports: [web, null, { endpoint: 3 }, { endpoint: "x:1", proto: "sctp" }, { proto: "tcp" }] }));
        compare(r.ports.length, 1);
    }

    function test_exposed_means_not_loopback() {
        verify(Ports.exposed(ssh));
        verify(!Ports.exposed(web));
        verify(Ports.exposed({ scope: "specific" }));
        compare(Ports.exposedCount([web, ssh]), 1);
        verify(!Ports.exposed(null));
    }

    function test_only_my_own_processes_can_be_opened() {
        verify(Ports.canJump(web));
        verify(!Ports.canJump(ssh));
        verify(!Ports.canJump({ owner: "self", pid: 1 }));
        verify(!Ports.canJump({ owner: "unknown", pid: 4242 }));
        verify(!Ports.canJump(null));
    }

    function test_text_names_reach_owner_and_service() {
        compare(Ports.title(web), "127.0.0.1:8080 · http-alt");
        compare(Ports.title({ endpoint: "[::]:9", service: null }), "[::]:9");
        compare(Ports.detail(web), "TCP · python3 (4242) · Solo este equipo");
        compare(Ports.detail(Object.assign({ project: { name: "tienda" } }, web)), "TCP · python3 (4242) · Proyecto tienda · Solo este equipo");
        compare(Ports.scopeText(ssh), "Todas las interfaces");
        compare(Ports.scopeText({ scope: "specific", address: "192.168.1.5" }), "Solo 192.168.1.5");
        compare(Ports.ownerText({ owner: "other" }).indexOf("Otro usuario"), 0);
        compare(Ports.ownerText({ owner: "unknown" }), "Proceso tuyo no localizado");
        compare(Ports.protoText({ proto: "udp" }), "UDP");
        compare(Ports.copyText(ssh), "[::]:22");
        compare(Ports.copyText(null), "");
    }

    function test_the_key_tells_apart_rows_of_one_endpoint() {
        const a = Object.assign({}, ssh, { uid: 969 });
        verify(Ports.key(a) !== Ports.key(ssh));
        compare(Ports.indexOf([web, ssh], Ports.key(ssh)), 1);
        compare(Ports.indexOf([web, ssh], ""), -1);
        compare(Ports.indexOf([web], Ports.key(ssh)), -1);
    }

    function test_summary_counts_listeners_and_exposed() {
        compare(Ports.summary([]), "");
        compare(Ports.summary([web, ssh]), "2 en escucha · 1 expuestos");
        compare(Ports.summary([web]), "1 en escucha · ninguno expuesto");
    }

    function test_a_container_is_named_with_its_project_once() {
        const port = Object.assign({}, ssh, { container: { id: "a", name: "tienda-web-1" }, project: { name: "tienda" } });
        compare(Ports.detail(port), "TCP · Contenedor tienda-web-1 · Todas las interfaces");
        port.container = { id: "a", name: "web" };
        compare(Ports.detail(port), "TCP · Contenedor web · Proyecto tienda · Todas las interfaces");
        verify(Ports.canStop(port));
        verify(!Ports.canStop(web));
        verify(!Ports.canStop(null));
    }

    function test_the_address_to_visit() {
        compare(Ports.webAddress(ssh), "http://localhost:22");
        compare(Ports.webAddress(web), "http://localhost:8080");
        compare(Ports.webAddress({ proto: "tcp", scope: "specific", family: "ipv4", address: "192.168.1.5", port: 80 }), "http://192.168.1.5:80");
        compare(Ports.webAddress({ proto: "tcp", scope: "loopback", family: "ipv6", address: "::1", port: 631 }), "http://[::1]:631");
        compare(Ports.webAddress({ proto: "udp", scope: "all", address: "0.0.0.0", port: 53 }), "");
        compare(Ports.webAddress(null), "");
    }

    function test_how_a_stop_ended() {
        compare(Ports.stopMessage(0, '{"outcome":"ok","detail":""}', "web"), "web está parado");
        compare(Ports.stopMessage(0, '{"outcome":"gone"}', "web"), "web ya no estaba en marcha");
        compare(Ports.stopMessage(0, '{"outcome":"failed","detail":"x"}', "web"), "No se pudo parar web: x");
        compare(Ports.stopMessage(1, "", "web"), "No se pudo parar web");
    }
}
