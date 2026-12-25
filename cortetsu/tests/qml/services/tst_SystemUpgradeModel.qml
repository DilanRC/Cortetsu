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

    function test_only_what_came_after_the_boot_waits_for_a_reboot() {
        const boot = Date.parse("2026-12-24T08:00:00-06:00");
        const list = [{ finished: "2026-12-24T09:00:00-0600", reboot: ["linux", "systemd"] }, { started: "2026-12-24T08:30:00-0600", finished: "", reboot: ["linux"] },
            { finished: "2026-12-24T07:41:00-0600", reboot: ["nvidia-utils"] }, { finished: "x", reboot: ["glibc"] }, null];
        compare(Model.pendingReboot(list, boot), ["linux", "systemd"]);
        compare(Model.pendingReboot(list, 0), [], "an unknown boot says nothing");
        compare(Model.pendingReboot(undefined, boot), []);
    }

    function test_the_way_back_needs_a_snapshot() {
        compare(Model.undoCommand([{ before: 593, after: 594 }, { before: 591, after: 592 }]), "sudo snapper -c root undochange 593..594");
        compare(Model.undoCommand([{ before: 593, after: 0, result: "failed" }]), "sudo snapper -c root undochange 593..0");
        for (const none of [[], null, [{ before: 0, after: 594 }], [{ before: "1; reboot", after: 2 }], [{ before: 593, after: 0, result: "open" }], [{ before: 0 }, { before: 591, after: 592 }]]) compare(Model.undoCommand(none), "");
    }

    function test_hook_errors_reach_the_view() {
        compare(Model.parse(status({})).warnings, [], "older helpers without the key");
        compare(Model.parse(status({ state: "done", phase: "done", warnings: ["mkinitcpio failed", 3] })).warnings,
            ["mkinitcpio failed"], "only text");
        compare(Model.parse(status({ warnings: "x" })).warnings, []);
    }

    function test_all_mode_steps_log_and_cancel() {
        const s = Model.parse(status({ mode: "all", phase: "aur", cancellable: true, log: ["a", 2, "b"],
            steps: { repo: "done", aur: "running", flatpak: "bogus" }, relogin: ["hyprland"], started_ms: 7 }));
        compare(s.mode, "all");
        compare(s.started, 7, "the run is told apart from the next one");
        compare(s.log, ["a", "b"], "only text lines");
        verify(s.cancellable);
        compare(Model.stepSummary(s), "Repositorios: hecho · AUR: en curso");
        compare(s.relogin, ["hyprland"]);
        compare(Model.stepSummary(Model.parse(status({ mode: "all", steps: { repo: "done", aur: "off", flatpak: "skipped" } }))),
            "Repositorios: hecho · Flatpak: no instalado", "the AUR left out by the user is not «no instalado»");
        const old = Model.parse(status({}));
        compare(old.mode, "repo", "older helpers: repositories only");
        compare(old.log, []);
        compare(old.started, 0);
        verify(!old.cancellable, "older helpers cannot cancel");
        compare(Model.stepSummary(old), "");
        const over = Model.parse(status({ state: "cancelled", phase: "cancelled", cancellable: true }));
        verify(over !== null && !over.cancellable, "a finished run is never cancellable");
        compare(Model.parse(status({ state: "cancelled", phase: "cancelled", percent: 100 })).percent, 99);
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

    function test_log_time_reads_pacman_offsets() {
        const d = Model.logTime("2026-12-08T01:42:13-0600");
        compare(d.getTime(), Date.UTC(2026, 11, 8, 7, 42, 13));
        compare(Model.logTime("nonsense"), null);
    }

    function test_origin_names_the_command() {
        compare(Model.origin("Ajustes"), "Ajustes");
        compare(Model.origin("pacman -Syu"), "Actualización del sistema");
        compare(Model.origin("pacman -S -y -u --config /etc/pacman.conf --"), "Actualización del sistema");
        compare(Model.origin("pacman -U --config /etc/pacman.conf -- /home/u/.cache/yay/foo/foo-1-1-x86_64.pkg.tar.zst"), "AUR");
        compare(Model.origin("pacman -S heaptrack"), "Instalación");
        compare(Model.origin("pacman -Rns foo"), "Eliminación");
        compare(Model.origin("pacman -U /tmp/x.pkg.tar.zst"), "Paquete local");
        compare(Model.origin(""), "Origen desconocido");
    }

    function test_change_summary_counts_each_operation() {
        compare(Model.changeSummary([{ op: "upgraded" }, { op: "upgraded" }, { op: "installed" }]), "2 actualizados · 1 instalado");
        compare(Model.changeSummary([]), "Sin cambios de paquetes");
        compare(Model.resultLabel("interrupted"), "Interrumpida");
        compare(Model.severityLabel("High"), "Alta");
        compare(Model.severityLabel("Unknown"), "Sin clasificar");
    }

    function test_advisory_types_are_in_spanish_and_a_new_one_is_kept() {
        compare(Model.advisoryType("arbitrary code execution"), "ejecución de código");
        compare(Model.advisoryType("Multiple Issues"), "varios problemas");
        compare(Model.advisoryType("something new"), "something new");
        compare(Model.advisoryType(undefined), "");
    }
}
