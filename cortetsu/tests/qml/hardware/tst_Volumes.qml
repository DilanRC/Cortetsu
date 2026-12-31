import QtQuick
import QtTest
import "../../../modules/hardware/Volumes.js" as Volumes
import "../../../modules/hardware/Format.js" as Format

TestCase {
    name: "Volumes"

    readonly property var stick: ({ device: "/dev/sdb1", title: "FOTOS", fstype: "exfat", size_bytes: 64021856256,
        mounted: true, mountpoint: "/run/media/u/FOTOS", kind: "usb", encrypted: false, read_only: false })

    function test_a_good_list_is_ready() {
        const r = Volumes.parseList(0, JSON.stringify({ volumes: [stick] }) + "\n");
        compare(r.state, "ready");
        compare(r.volumes.length, 1);
        compare(Volumes.parseList(0, '{"volumes":[]}').volumes.length, 0);
    }

    function test_anything_else_is_an_error_never_an_empty_list() {
        compare(Volumes.parseList(1, '{"error":"lsblk: boom","volumes":[]}').state, "error");
        compare(Volumes.parseList(1, '{"error":"lsblk: boom","volumes":[]}').error, "lsblk: boom");
        compare(Volumes.parseList(0, "not json").state, "error");
        compare(Volumes.parseList(0, "null").state, "error");
        compare(Volumes.parseList(0, '{"volumes":"x"}').state, "error");
        compare(Volumes.parseList(0, null).state, "error");
    }

    function test_rows_without_a_dev_path_are_dropped() {
        const r = Volumes.parseList(0, JSON.stringify({ volumes: [stick, { device: "sdb2" }, null, { device: 3 }] }));
        compare(r.volumes.length, 1);
    }

    function test_action_outcome_comes_from_the_probe() {
        compare(Volumes.parseAction(0, '{"outcome":"ok","mountpoint":"/run/media/u/X"}').mountpoint, "/run/media/u/X");
        compare(Volumes.parseAction(0, '{"outcome":"busy"}').outcome, "busy");
        compare(Volumes.parseAction(0, '{"outcome":"not-removable"}').outcome, "not-removable");
        compare(Volumes.parseAction(0, '{"outcome":"bogus"}').outcome, "failed");
        compare(Volumes.parseAction(2, '{"outcome":"ok"}').outcome, "failed");
        compare(Volumes.parseAction(0, "nope").outcome, "failed");
        compare(Volumes.parseAction(0, null).outcome, "failed");
    }

    function test_messages_name_the_volume_and_the_reason() {
        compare(Volumes.message("mount", "ok", "FOTOS", "/run/media/u/FOTOS"), "FOTOS montado en /run/media/u/FOTOS");
        compare(Volumes.message("eject", "ok", "FOTOS", ""), "FOTOS expulsado: ya puedes retirarlo");
        verify(Volumes.message("unmount", "busy", "FOTOS", "").indexOf("está en uso") >= 0);
        verify(Volumes.message("mount", "denied", "FOTOS", "").indexOf("no autorizó") >= 0);
        verify(Volumes.message("eject", "unmounted", "FOTOS", "").indexOf("ya puedes retirarlo") >= 0);
        verify(Volumes.message("mount", "not-removable", "FOTOS", "").indexOf("ya no está conectado") >= 0);
        verify(Volumes.message("mount", "failed", "FOTOS", "").indexOf("No se pudo") >= 0);
        verify(Volumes.message("mount", "unavailable", "FOTOS", "").indexOf("udisksctl") >= 0);
    }

    function test_detail_and_icon() {
        compare(Volumes.detail(stick, Format.bytes), "exfat · 59.63 GiB · /run/media/u/FOTOS");
        const locked = { fstype: "ext4", size_bytes: 15991308288, mounted: false, mountpoint: "", read_only: true, encrypted: true };
        compare(Volumes.detail(locked, Format.bytes), "ext4 · 14.89 GiB · Sin montar · solo lectura · cifrado");
        compare(Volumes.icon(stick), "usb");
        compare(Volumes.icon({ kind: "card" }), "sd_card");
        compare(Volumes.icon(locked), "lock");
        compare(Volumes.icon({ kind: "disk" }), "hard_drive");
    }

    function test_selection_is_found_by_device() {
        compare(Volumes.indexOf([stick], "/dev/sdb1"), 0);
        compare(Volumes.indexOf([stick], "/dev/sdc1"), -1);
        compare(Volumes.indexOf([], ""), -1);
    }

    function test_a_partial_eject_says_what_was_done() {
        const name = d => ({ "/dev/sdb1": "FOTOS", "/dev/sdb2": "Backup" })[d] ?? d;
        compare(Volumes.partial(["/dev/sdb1"], "/dev/sdb2", name, "busy"), "FOTOS desmontado; Backup sigue en uso");
        compare(Volumes.partial(["/dev/sdb1"], "/dev/sdd1", name, "lock-failed"), "FOTOS desmontado; /dev/sdd1 no se pudo cerrar");
        compare(Volumes.partial(["/dev/sdb1"], "", name, "busy"), "FOTOS desmontado; la unidad no se apagó");
        compare(Volumes.partial([], "/dev/sdb2", name, "busy"), "Lo que está en uso es Backup");
        compare(Volumes.partial([], "/dev/sdb2", name, "lock-failed"), "");
    }

    function test_new_outcomes_and_their_extras() {
        const r = Volumes.parseAction(0, '{"outcome":"lock-failed","unmounted":["/dev/sdb1"],"blocked":"/dev/sdd1"}');
        compare(r.outcome, "lock-failed");
        compare(r.unmounted.length, 1);
        compare(r.blocked, "/dev/sdd1");
        compare(Volumes.parseAction(0, '{"outcome":"siblings-mounted","detail":"SLOT0"}').outcome, "siblings-mounted");
        compare(Volumes.parseAction(0, '{"outcome":"ok"}').unmounted.length, 0);
        verify(Volumes.message("eject", "siblings-mounted", "SLOT1", "", "SLOT0").indexOf("Desmonta las otras ranuras primero (SLOT0)") === 0);
        verify(Volumes.message("eject", "lock-failed", "SECRETOS", "", "").indexOf("cifrado") >= 0);
    }
}
