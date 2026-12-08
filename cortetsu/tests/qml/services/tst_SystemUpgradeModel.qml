import QtQuick
import QtTest
import "../../../services/SystemUpgradeModel.js" as Model

TestCase {
    name: "SystemUpgradeModel"

    function status(fields) {
        return JSON.stringify(Object.assign({ state: "running", phase: "download", percent: 42, packages: [{ name: "bash", size: 10 }], updated_ms: 1000 }, fields));
    }

    function test_reads_a_valid_status() {
        const s = Model.parse(status({ bytes: 5, download: 10, pacnew: ["/etc/a.pacnew"] }));
        compare(s.phase, "download");
        compare(s.percent, 42);
        compare(s.packages.length, 1);
        compare(s.pacnew[0], "/etc/a.pacnew");
    }

    function test_malformed_is_unknown_never_done() {
        compare(Model.parse("{"), null);
        compare(Model.parse("null"), null);
        compare(Model.parse(status({ phase: "dancing" })), null);
        compare(Model.parse(status({ state: "maybe" })), null);
        compare(Model.parse(status({ packages: "bash" })), null);
        compare(Model.parse(status({ percent: "x" })), null);
    }

    function test_only_done_shows_100() {
        compare(Model.parse(status({ percent: 100 })).percent, 99);
        compare(Model.parse(status({ state: "failed", phase: "failed", percent: 100 })).percent, 99);
        compare(Model.parse(status({ state: "done", phase: "done", percent: 100 })).percent, 100);
    }

    function test_a_silent_run_is_stale() {
        const s = Model.parse(status({}));
        verify(!Model.stale(s, 1000 + Model.STALE_MS));
        verify(Model.stale(s, 1001 + Model.STALE_MS));
        verify(!Model.stale(Model.parse(status({ state: "done", phase: "done" })), 1e12));
    }

    function test_sizes() {
        compare(Model.size(0), "—");
        compare(Model.size(512), "512 B");
        compare(Model.size(2048), "2 KiB");
        compare(Model.size(2107124), "2.0 MiB");
        compare(Model.size(970000000), "925 MiB");
        compare(Model.size(3 * 1024 * 1024 * 1024), "3.0 GiB");
        compare(Model.total([{ size: 1 }, { size: 2 }, {}]), 3);
    }

    function test_eta_from_missing_bytes_and_speed() {
        compare(Model.eta({ download: 100, bytes: 40, speed: 2 }), "quedan 30 s");
        compare(Model.eta({ download: 600, bytes: 0, speed: 2 }), "quedan 5 min");
        compare(Model.eta({ download: 7200, bytes: 0, speed: 1 }), "quedan 2 h 0 min");
        compare(Model.eta({ download: 100, bytes: 40, speed: 0 }), "");
        compare(Model.eta({ download: 100, bytes: 100, speed: 5 }), "");
        compare(Model.eta(null), "");
    }
}
