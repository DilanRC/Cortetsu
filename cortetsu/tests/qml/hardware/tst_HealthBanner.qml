import QtQuick
import QtTest
import "../../../modules/hardware/Health.js" as Health
import "../../../modules/hardware/summary"

// F5 H-2: the banner with a captured health answer. The probe, the clipboard
// and the terminal are doubles: the banner only emits what was asked.
TestCase {
    id: testCase
    name: "HardwareHealthBanner"
    when: windowShown
    visible: true
    width: 900
    height: 700

    readonly property var labels: ({ io: "E/S", system: "Sistema" })
    readonly property var base: ({ cpu: { usage: 5, temp_c: 50 }, memory: { usage: 40 }, disk: { usage: 50 }, gpus: [], battery: { present: false } })

    function extra(disks, system, user) {
        return Health.parseProbe(JSON.stringify({
            disks: disks, units: { system: system || [], user: user || [], ignored: 0 }, errors: {}
        }));
    }
    function unit(name, scope, description) {
        return { unit: name, scope: scope || "system", description: description || "" };
    }

    Component {
        id: bannerComponent

        HealthBanner {
            id: banner
            property var requests: []
            width: 800
            snapshot: testCase.base
            status: "live"
            sampleTime: new Date(2026, 11, 19, 12, 0, 0)
            pageLabels: testCase.labels
            onPageRequested: target => requests.push(["page", target])
            onUnitCopyRequested: unit => requests.push(["copy", unit])
            onUnitLogRequested: (unit, scope) => requests.push(["log", unit, scope])
        }
    }

    function make(extraValue) {
        const banner = createTemporaryObject(bannerComponent, testCase, { health: Health.evaluate(testCase.base, extraValue) });
        verify(banner);
        return banner;
    }
    function child(parentItem, name) {
        const queue = [parentItem];
        while (queue.length) {
            const item = queue.shift();
            if (item.objectName === name)
                return item;
            for (const next of item.children)
                queue.push(next);
        }
        return null;
    }
    function all(parentItem, name) {
        const found = [];
        const queue = [parentItem];
        while (queue.length) {
            const item = queue.shift();
            if (item.objectName === name)
                found.push(item);
            for (const next of item.children)
                queue.push(next);
        }
        return found;
    }

    function test_healthy_disks_and_no_units_leave_the_banner_calm() {
        const banner = make(extra([{ id: "a", model: "SAMSUNG", alerts: [] }]));
        compare(banner.issues.length, 0);
        compare(child(banner, "healthHeadline").text, "Todo en orden");
        verify(!banner.unitsShown);
    }

    function test_a_worn_disk_is_named_with_its_value_and_limit() {
        const banner = make(extra([{ id: "a", model: "SAMSUNG", alerts: [{ kind: "wear", severity: "warning", value: 93, limit: 90 }] }]));
        compare(banner.issues.length, 1);
        compare(banner.issueTitle(banner.issues[0]), "Disco SAMSUNG desgastado al 93 %");
        verify(banner.issueDetail(banner.issues[0]).indexOf("90 %") >= 0);
        compare(child(banner, "healthHeadline").text, "Conviene revisar");
    }

    function test_every_disk_alert_kind_has_its_own_spanish_text() {
        const banner = make(null);
        const cases = {
            "smart-warning": "aviso crítico de SMART",
            "smart-failing": "SMART anuncia un fallo",
            "wear": "desgastado al 95 %",
            "media-errors": "5 errores de medio",
            "bad-sectors": "5 sectores defectuosos",
            "temperature": "a 95 °C"
        };
        for (const kind in cases) {
            const title = banner.issueTitle({ kind: "disk-smart", sub: kind, value: kind === "wear" || kind === "temperature" ? 95 : 5, label: "D", flags: [] });
            verify(title.indexOf(cases[kind]) >= 0, `${kind}: ${title}`);
        }
    }

    function test_a_critical_smart_warning_makes_the_banner_critical() {
        const banner = make(extra([{ id: "a", model: "D", alerts: [{ kind: "smart-warning", severity: "critical", value: ["spare"], limit: null }] }]));
        compare(child(banner, "healthHeadline").text, "Requiere atención ahora");
        compare(banner.issueDetail(banner.issues[0]), "spare");
    }

    function test_failed_units_show_a_count_with_the_first_names() {
        const banner = make(extra([], [unit("a.service"), unit("b.service"), unit("c.service")], [unit("u.service", "user")]));
        compare(banner.issues.length, 1);
        compare(banner.issueTitle(banner.issues[0]), "4 servicios fallidos");
        compare(banner.issueDetail(banner.issues[0]), "a.service · b.service…");
        const one = make(extra([], [unit("a.service")]));
        compare(one.issueTitle(one.issues[0]), "1 servicio fallido");
    }

    function test_the_list_is_closed_until_the_row_is_activated_and_toggles() {
        const banner = make(extra([], [unit("a.service", "system", "Servicio A"), unit("u.service", "user", "Servicio U")]));
        const list = child(banner, "failedUnits");
        verify(!list.visible);
        const rows = child(banner, "healthIssues");
        verify(rows.count === 1);
        const row = rows.itemAt(0);
        row.forceActiveFocus();
        keyClick(Qt.Key_Return);
        verify(banner.unitsShown);
        verify(list.visible);
        compare(all(list, "failedUnitName").length, 2);
        compare(all(list, "failedUnitName")[0].text, "a.service");
        compare(row.destination, "Ocultar");
        keyClick(Qt.Key_Space);
        verify(!banner.unitsShown);
        compare(banner.requests.length, 0, "the unit row never navigates");
    }

    function test_a_disk_row_still_goes_to_its_page() {
        const banner = make(extra([{ id: "a", model: "D", alerts: [{ kind: "wear", severity: "warning", value: 91, limit: 90 }] }]));
        const row = child(banner, "healthIssues").itemAt(0);
        row.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(banner.requests, [["page", "io"]]);
    }

    function test_copy_and_log_only_emit_the_unit_and_its_scope() {
        const banner = make(extra([], [unit("a.service")], [unit("u.service", "user")]));
        banner.unitsOpen = true;
        const list = child(banner, "failedUnits");
        const copies = all(list, "failedUnitCopy");
        const logs = all(list, "failedUnitLog");
        compare(copies.length, 2);
        copies[0].clicked();
        logs[0].clicked();
        logs[1].clicked();
        compare(banner.requests, [["copy", "a.service"], ["log", "a.service", "system"], ["log", "u.service", "user"]]);
    }

    function test_copy_marks_the_unit_then_clears() {
        const banner = make(extra([], [unit("a.service")]));
        banner.unitsOpen = true;
        const list = child(banner, "failedUnits");
        banner.noteCopied("a.service");
        compare(list.copiedUnit, "a.service");
        tryCompare(list, "copiedUnit", "", 3000);
    }

    function test_a_long_list_shows_four_rows_and_counts_the_rest() {
        const units = [];
        for (let i = 0; i < 7; ++i)
            units.push(unit(`u${i}.service`));
        const banner = make(extra([], units));
        banner.unitsOpen = true;
        const list = child(banner, "failedUnits");
        compare(all(list, "failedUnitName").length, 4);
        const more = child(list, "failedUnitsMore");
        verify(more.visible);
        verify(more.text.indexOf("y 3 más") === 0, more.text);
    }

    function test_the_list_closes_itself_when_the_units_recover() {
        const banner = make(extra([], [unit("a.service")]));
        banner.unitsOpen = true;
        verify(banner.unitsShown);
        banner.health = Health.evaluate(testCase.base, extra([], []));
        verify(!banner.unitsShown);
        verify(!child(banner, "failedUnits").visible);
    }
}
