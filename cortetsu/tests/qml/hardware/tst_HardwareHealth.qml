import QtQuick
import QtTest
import "../../../modules/hardware/Health.js" as Health
import "../../../modules/hardware/Navigation.js" as HardwareNavigation

TestCase {
    name: "HardwareHealth"

    function reading(overrides) {
        return Object.assign({
            cpu: { usage: 12, temp_c: 55 },
            memory: { usage: 40 },
            disk: { usage: 50 },
            battery: { present: true, percent: 80, status: "Discharging" },
            gpus: [{ vendor: "AMD", temp_c: 50 }, { vendor: "NVIDIA", temp_c: 48 }]
        }, overrides || {});
    }

    function test_no_reading_is_unknown_not_ok() {
        compare(Health.evaluate({}).level, "unknown");
        compare(Health.evaluate(null).level, "unknown");
        compare(Health.evaluate({}).issues.length, 0);
    }

    function test_ordinary_reading_is_ok() {
        const result = Health.evaluate(reading());
        compare(result.level, "ok");
        compare(result.issues.length, 0);
    }

    function test_thresholds_are_inclusive() {
        compare(Health.evaluate(reading({ disk: { usage: 89.9 } })).level, "ok");
        const warning = Health.evaluate(reading({ disk: { usage: 90 } }));
        compare(warning.level, "attention");
        compare(warning.issues[0].severity, "warning");
        compare(Health.evaluate(reading({ disk: { usage: 96 } })).level, "critical");
    }

    function test_issue_names_metric_value_and_destination() {
        const issue = Health.evaluate(reading({ disk: { usage: 93.4 } })).issues[0];
        compare(issue.id, "disk");
        compare(issue.kind, "disk");
        compare(issue.value, 93.4);
        compare(issue.target, "io");
        verify(HardwareNavigation.pages[issue.target] !== undefined);
    }

    function test_every_target_is_a_page() {
        const result = Health.evaluate(reading({
            cpu: { temp_c: 99 },
            memory: { usage: 97 },
            disk: { usage: 97 },
            battery: { present: true, percent: 5, status: "Discharging" },
            gpus: [{ vendor: "AMD", temp_c: 95 }]
        }));
        compare(result.issues.length, 5);
        for (const issue of result.issues)
            verify(HardwareNavigation.pages[issue.target] !== undefined, issue.id);
    }

    function test_missing_sensor_is_not_an_issue() {
        const result = Health.evaluate(reading({
            cpu: { usage: 10, temp_c: null },
            gpus: [{ vendor: "AMD" }]
        }));
        compare(result.level, "ok");
    }

    function test_each_gpu_is_reported_on_its_own() {
        const result = Health.evaluate(reading({
            gpus: [{ vendor: "AMD", temp_c: 60 }, { vendor: "NVIDIA", temp_c: 88 }]
        }));
        compare(result.issues.length, 1);
        compare(result.issues[0].id, "gpu-temp-1");
        compare(result.issues[0].label, "NVIDIA");
    }

    function test_low_battery_only_matters_while_discharging() {
        const low = { present: true, percent: 8, status: "Charging" };
        compare(Health.evaluate(reading({ battery: low })).level, "ok");
        low.status = "Discharging";
        compare(Health.evaluate(reading({ battery: low })).level, "critical");
        compare(Health.evaluate(reading({ battery: { present: false } })).level, "ok");
    }

    function test_critical_issues_come_first() {
        const result = Health.evaluate(reading({
            cpu: { temp_c: 91 },
            disk: { usage: 97 }
        }));
        compare(result.level, "critical");
        compare(result.issues[0].id, "disk");
        compare(result.issues[1].id, "cpu-temp");
    }

    // ---- F5 H-2: disk health and failed units ----

    readonly property string probeOk: JSON.stringify({
        time: 1,
        disks: [{ id: "NVME_1", model: "SAMSUNG MZVL8512HFLU-00BH1", kind: "nvme", severity: "ok", alerts: [] }],
        units: { system: [], user: [], ignored: 0 },
        errors: {}
    })

    function probe(overrides) {
        return Health.parseProbe(JSON.stringify(Object.assign(JSON.parse(probeOk), overrides || {})));
    }

    function test_a_probe_answer_that_is_not_one_is_null_never_healthy() {
        verify(Health.parseProbe(probeOk) !== null);
        compare(Health.parseProbe(""), null);
        compare(Health.parseProbe("not json"), null);
        compare(Health.parseProbe("null"), null);
        compare(Health.parseProbe(null), null);
        compare(Health.parseProbe('{"disks":[]}'), null);
        compare(Health.parseProbe('{"disks":"x","units":{"system":[],"user":[]}}'), null);
    }

    function test_a_healthy_disk_and_no_failed_units_add_nothing() {
        const result = Health.evaluate(reading(), probe());
        compare(result.level, "ok");
        compare(result.issues.length, 0);
    }

    function test_without_a_reading_the_extra_does_not_invent_a_verdict() {
        compare(Health.evaluate({}, probe({ units: { system: [{ unit: "a.service" }], user: [], ignored: 0 } })).level, "unknown");
    }

    function test_each_disk_alert_is_an_issue_on_the_io_page() {
        const extra = probe({ disks: [{ id: "NVME_1", model: "SAMSUNG", alerts: [
            { kind: "smart-warning", severity: "critical", value: ["spare", "temperature"], limit: null },
            { kind: "wear", severity: "warning", value: 93, limit: 90 },
            { kind: "media-errors", severity: "warning", value: 3, limit: 0 },
            { kind: "temperature", severity: "critical", value: 91.5, limit: 84.85 }
        ] }] });
        const result = Health.evaluate(reading(), extra);
        compare(result.level, "critical");
        compare(result.issues.length, 4);
        for (const issue of result.issues) {
            compare(issue.kind, "disk-smart");
            compare(issue.target, "io");
            compare(issue.label, "SAMSUNG");
            verify(HardwareNavigation.pages[issue.target] !== undefined);
        }
        compare(result.issues[0].severity, "critical");
        const wear = result.issues.find(i => i.sub === "wear");
        compare(wear.value, 93);
        compare(wear.limit, 90);
        compare(result.issues.find(i => i.sub === "smart-warning").flags.length, 2);
        compare(result.issues.find(i => i.sub === "smart-warning").value, 2);
    }

    function test_alerts_with_an_unknown_severity_are_ignored() {
        const extra = probe({ disks: [{ id: "x", alerts: [{ kind: "wear", severity: "ok", value: 1 }, { kind: "wear", severity: "bogus", value: 99 }] }] });
        compare(Health.evaluate(reading(), extra).issues.length, 0);
    }

    function test_failed_units_are_one_warning_issue_with_the_list() {
        const extra = probe({ units: {
            system: [{ unit: "bluetooth-mesh.service", description: "Mesh", scope: "system" }],
            user: [{ unit: "ydotool.service", description: "", scope: "user" }], ignored: 3 } });
        const result = Health.evaluate(reading(), extra);
        compare(result.level, "attention");
        compare(result.issues.length, 1);
        const issue = result.issues[0];
        compare(issue.kind, "units");
        compare(issue.severity, "warning");
        compare(issue.value, 2);
        compare(issue.units.map(u => u.unit), ["bluetooth-mesh.service", "ydotool.service"]);
        verify(HardwareNavigation.pages[issue.target] !== undefined);
    }

    function test_units_without_a_name_are_dropped() {
        const extra = probe({ units: { system: [{ unit: "" }, null, { description: "x" }], user: [], ignored: 0 } });
        compare(extra.units.system.length, 0);
    }

    function test_log_command_is_argv_and_refuses_anything_that_could_be_an_option() {
        compare(Health.logCommand("cups.service", "system"), ["journalctl", "-e", "-u", "cups.service"]);
        compare(Health.logCommand("ydotool.service", "user"), ["journalctl", "--user", "-e", "-u", "ydotool.service"]);
        compare(Health.logCommand("app@1.service", "bogus"), ["journalctl", "-e", "-u", "app@1.service"]);
        compare(Health.logCommand("--vacuum-size=1K", "system"), []);
        compare(Health.logCommand("-u", "system"), []);
        compare(Health.logCommand("", "system"), []);
        compare(Health.logCommand(null, "system"), []);
        compare(Health.logCommand("a b.service", "system"), []);
    }

    function test_unchecked_names_what_the_probe_could_not_vouch_for() {
        compare(Health.unchecked(null, ""), [], "not used: nothing to say");
        compare(Health.unchecked(null, "error").map(u => u.kind), ["disks", "units"]);
        compare(Health.unchecked(probe(), "live"), []);
        compare(Health.unchecked(probe({ errors: { units_system: "x" } }), "live").map(u => u.kind), ["units"]);
        compare(Health.unchecked(probe({ errors: { disks: "x" } }), "live").map(u => u.kind), ["disks"]);
        compare(Health.unchecked(probe(), "error").map(u => u.kind), ["old"]);
        const stale = probe({ disks: [{ id: "a", model: "M", alerts: [], smart_stale: true }] });
        compare(Health.unchecked(stale, "live"), [{ kind: "smart-stale", label: "M" }]);
        const partial = probe({ disks: [{ id: "a", alerts: [], partial: true }] });
        compare(Health.unchecked(partial, "live"), [{ kind: "smart-partial", label: "a" }]);
        // hwmon-only disks are partial too, but the udisks error already says so
        const both = probe({ errors: { disks: "x" }, disks: [{ id: "a", alerts: [], partial: true }] });
        compare(Health.unchecked(both, "live").map(u => u.kind), ["disks"]);
    }

    function test_smart_time_is_the_newest_fresh_reading() {
        const extra = probe({ disks: [
            { id: "a", alerts: [], smart_updated: 100, smart_stale: false },
            { id: "b", alerts: [], smart_updated: 300, smart_stale: false },
            { id: "c", alerts: [], smart_updated: 900, smart_stale: true }] });
        compare(Health.smartTime(extra), 300);
        compare(Health.smartTime(null), 0);
    }

    function test_info_alerts_are_not_issues() {
        const extra = probe({ disks: [{ id: "a", model: "M", alerts: [{ kind: "media-errors", severity: "info", value: 3, limit: 3 }] }] });
        compare(Health.evaluate(reading(), extra).issues.length, 0);
    }
}
