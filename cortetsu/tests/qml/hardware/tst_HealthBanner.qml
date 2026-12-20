import QtQuick
import QtTest
import "../../../modules/hardware/Health.js" as Health
import "../../../modules/hardware"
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

    function make(extraValue, status, time) {
        const banner = createTemporaryObject(bannerComponent, testCase, {
            health: Health.evaluate(testCase.base, extraValue),
            extra: extraValue,
            healthStatus: status ?? "",
            healthTime: time ?? null
        });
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

    // ---- a probe that did not check must not read as "all fine" ----

    function healthy(overrides) {
        return Health.parseProbe(JSON.stringify(Object.assign({
            disks: [{ id: "a", model: "SAMSUNG", alerts: [], smart_updated: Math.floor(Date.now() / 1000), smart_stale: false, partial: false }],
            units: { system: [], user: [], ignored: 0 },
            errors: {}
        }, overrides || {})));
    }

    function test_a_checked_machine_is_all_fine_and_shows_the_smart_time() {
        const banner = make(healthy(), "live");
        compare(child(banner, "healthHeadline").text, "Todo en orden");
        verify(banner.detail.indexOf("SMART de las") >= 0, banner.detail);
        compare(banner.unchecked.length, 0);
    }

    function test_without_the_probe_the_banner_works_as_before() {
        const banner = make(null);
        compare(child(banner, "healthHeadline").text, "Todo en orden");
        compare(banner.unchecked.length, 0);
    }

    function test_no_answer_yet_says_what_was_not_checked() {
        for (const status of ["error", "loading"]) {
            const banner = make(null, status);
            compare(child(banner, "healthHeadline").text, "Sin avisos en lo comprobado", status);
            verify(banner.detail.indexOf("Salud del disco no comprobada") >= 0, banner.detail);
            verify(banner.detail.indexOf("Servicios no comprobados") >= 0, banner.detail);
        }
    }

    function test_a_partial_answer_names_only_the_part_that_failed() {
        const units = make(healthy({ errors: { units_user: "systemctl: boom" } }), "live");
        compare(child(units, "healthHeadline").text, "Sin avisos en lo comprobado");
        verify(units.detail.indexOf("Servicios no comprobados") >= 0);
        verify(units.detail.indexOf("Salud del disco") < 0);
        const disks = make(healthy({ errors: { disks: "udisks2: boom" } }), "live");
        verify(disks.detail.indexOf("Salud del disco no comprobada") >= 0);
        verify(disks.detail.indexOf("Servicios") < 0);
    }

    function test_stale_smart_and_missing_live_attributes_are_not_called_healthy() {
        const stale = make(healthy({ disks: [{ id: "a", model: "SAMSUNG", alerts: [], smart_updated: 0, smart_stale: true }] }), "live");
        compare(child(stale, "healthHeadline").text, "Sin avisos en lo comprobado");
        verify(stale.detail.indexOf("SMART sin lectura reciente (SAMSUNG)") >= 0, stale.detail);
        verify(stale.detail.indexOf("SMART de las") < 0, "a stale reading is not shown as a time");
        const partial = make(healthy({ disks: [{ id: "a", model: "SAMSUNG", alerts: [], partial: true, smart_stale: false }] }), "live");
        verify(partial.detail.indexOf("Desgaste y errores de SAMSUNG no comprobados") >= 0, partial.detail);
    }

    function test_a_failed_run_keeps_the_old_answer_and_marks_it_old() {
        const banner = make(healthy(), "error", new Date(2026, 11, 19, 9, 5, 0));
        verify(banner.detail.indexOf("datos de las 09:05") >= 0, banner.detail);
        compare(child(banner, "healthHeadline").text, "Sin avisos en lo comprobado");
    }

    function test_an_issue_still_wins_over_an_unchecked_part() {
        const banner = make(healthy({ errors: { disks: "x" }, units: { system: [{ unit: "a.service", scope: "system" }], user: [], ignored: 0 } }), "live");
        compare(child(banner, "healthHeadline").text, "Conviene revisar");
        verify(banner.detail.indexOf("Salud del disco no comprobada") >= 0);
    }

    // ---- the strip in the smallest window ----

    Component {
        id: pageComponent

        OverviewPage {
            snapshot: ({ cpu: { usage: 5, temp_c: 50, per_core: [1, 2] }, memory: { usage: 40 }, disk: { usage: 50 }, gpus: [{ vendor: "AMD", temp_c: 50 }], battery: { present: false }, processes: [], timestamp: 1 })
            status: "live"
            sampleTime: new Date(2026, 11, 19, 12, 0, 0)
            cpuHistory: []
            historyLength: 80
            historySeconds: 160
            powerProfile: "balanced"
            pageLabels: testCase.labels
        }
    }

    // The worst strip: six disk and unit issues in two columns plus the open
    // list of four units and its "y N más" line.
    function test_the_worst_strip_leaves_the_meters_room_in_the_smallest_window() {
        const units = [];
        for (let i = 0; i < 9; ++i)
            units.push(unit(`servicio-largo-numero-${i}.service`, i % 2 ? "user" : "system", "Descripción larga del servicio fallido número " + i));
        const disks = [{ id: "a", model: "SAMSUNG MZVL8512HFLU-00BH1", alerts: [
            { kind: "smart-warning", severity: "critical", value: ["spare", "temperature"], limit: null },
            { kind: "wear", severity: "warning", value: 93, limit: 90 },
            { kind: "media-errors", severity: "warning", value: 3, limit: 0 },
            { kind: "temperature", severity: "critical", value: 91.5, limit: 84.85 }
        ], smart_updated: 1, smart_stale: false }];
        // 1280x720 leaves a 648 px panel; the page gets about 500 below the
        // header and tabs.
        const sizes = [[1000, 500], [1120, 600]];
        for (const [width, height] of sizes) {
            const page = createTemporaryObject(pageComponent, testCase, { width: width, height: height, healthExtra: extra(disks, units.slice(0, 5), units.slice(5)), healthStatus: "live" });
            verify(page);
            const banner = child(page, "healthBanner");
            verify(banner.unitIssue !== null);
            banner.unitsOpen = true;
            wait(50);
            const list = child(banner, "failedUnits");
            const rows = all(list, "failedUnitName").length;
            compare(rows, banner.listRows);
            verify(rows >= 1 && rows <= 4);
            verify(child(list, "failedUnitsMore").visible, "the rest is counted, never clipped");
            // Nothing is clipped at the right or the bottom...
            verify(list.height === list.implicitHeight && list.implicitHeight > 0);
            verify(banner.y + banner.height <= page.height, `banner ${banner.height} in ${height}`);
            // ...and the meters keep a usable block.
            const meters = child(page, "cpuBlock");
            // (six simultaneous issues plus the open list is the extreme case:
            // the block shrinks but stays a readable gauge, never negative.)
            verify(meters.height >= 60, `cpu block ${meters.height} px in ${width}x${height}`);
            console.log(`strip ${width}x${height}: ${rows} rows, banner ${banner.height}, cpu block ${meters.height}`);
        }
    }

    // The usual case: failed units only, list open, smallest window.
    function test_the_usual_open_list_keeps_the_meters_usable_in_the_smallest_window() {
        const units = [];
        for (let i = 0; i < 7; ++i)
            units.push(unit(`servicio-${i}.service`, "system", "Descripción " + i));
        const page = createTemporaryObject(pageComponent, testCase, { width: 1000, height: 500, healthExtra: extra([], units), healthStatus: "live" });
        const banner = child(page, "healthBanner");
        const closed = child(page, "cpuBlock").height;
        banner.unitsOpen = true;
        wait(50);
        const rows = all(child(banner, "failedUnits"), "failedUnitName").length;
        const open = child(page, "cpuBlock").height;
        console.log(`usual 1000x500: ${rows} rows, cpu block ${closed} closed, ${open} open`);
        verify(rows >= 1, `${rows} rows`);
        verify(open >= 120, `cpu block ${open} px`);
        verify(banner.y + banner.height <= page.height);
    }
}
