import QtQuick
import QtTest
import "../../../modules/worldclock/WorldClockModel.js" as Model

// What the world clock card shows for a helper report: the offset and day
// labels, the clock between two helper calls, and the zone preference.
TestCase {
    name: "WorldClockModel"

    // 2026-07-01 18:00 in Costa Rica (UTC-6) = 2026-07-02 00:00Z.
    readonly property real now: Date.UTC(2026, 6, 2, 0, 0, 0) / 1000
    readonly property var here: ({ zone: "America/Costa_Rica", offset: -21600, nextChange: null })

    function zone(name, offset, extra) {
        return Object.assign({ zone: name, city: name.split("/").pop().replace("_", " "), offset: offset, nextChange: null }, extra ?? {});
    }

    function test_offset_labels() {
        compare(Model.offsetLabel(0), "Misma hora");
        compare(Model.offsetLabel(300 * 1), "+5 h");
        compare(Model.offsetLabel(480), "+8 h");
        compare(Model.offsetLabel(-90), "−1 h 30");
        compare(Model.offsetLabel(690), "+11 h 30");
        compare(Model.offsetLabel(765 + 540), "+21 h 45");
        compare(Model.offsetLabel(45), "+45 min");
        compare(Model.offsetLabel(-30), "−30 min");
        compare(Model.offsetLabel(undefined), "Misma hora");
    }

    function test_day_labels() {
        compare(Model.dayLabel(-2), "anteayer");
        compare(Model.dayLabel(-1), "ayer");
        compare(Model.dayLabel(0), "hoy");
        compare(Model.dayLabel(1), "mañana");
        compare(Model.dayLabel(2), "pasado mañana");
        compare(Model.dayLabel(3), "en 3 días");
    }

    function test_clock_text() {
        compare(Model.clockText(14, 5, false), "14:05");
        compare(Model.clockText(0, 0, false), "00:00");
        compare(Model.clockText(0, 5, true), "12:05 a. m.");
        compare(Model.clockText(12, 30, true), "12:30 p. m.");
        compare(Model.clockText(23, 59, true), "11:59 p. m.");
    }

    function test_rows_for_the_four_reference_zones() {
        const report = {
            local: here,
            zones: [
                zone("America/Costa_Rica", -21600),
                zone("Europe/Madrid", 7200),
                zone("Asia/Kolkata", 19800),
                zone("Pacific/Chatham", 45900),
                { zone: "No/Existe", error: "zona desconocida" }
            ]
        };
        const rows = Model.rows(report, now, false);
        compare(rows.length, 5);
        compare(rows[0].time, "18:00");
        compare(rows[0].detail, "Hoy · Misma hora");
        compare(rows[1].time, "02:00");
        compare(rows[1].detail, "Mañana · +8 h");
        compare(rows[2].time, "05:30");
        compare(rows[2].difference, "+11 h 30");
        compare(rows[3].time, "12:45");
        compare(rows[3].difference, "+18 h 45");
        compare(rows[3].dayDelta, 1);
        compare(rows[4].error, "zona desconocida");
        compare(Model.rows(report, now, true)[2].time, "5:30 a. m.");
    }

    function test_the_clock_follows_the_minute_without_the_helper() {
        const report = { local: here, zones: [zone("Europe/Madrid", 7200)] };
        compare(Model.rows(report, now + 60, false)[0].time, "02:01");
        // Madrid passes midnight when Costa Rica reaches 16:00: relative day follows.
        compare(Model.rows(report, now - 2 * 3600 - 1, false)[0].relative, "Hoy");
        compare(Model.rows(report, now - 2 * 3600, false)[0].relative, "Mañana");
    }

    function test_two_days_apart() {
        const baker = { zone: "Etc/GMT+12", offset: -43200, nextChange: null };
        const kiritimati = zone("Pacific/Kiritimati", 50400);
        const row = Model.row(kiritimati, baker, Date.UTC(2026, 6, 1, 11, 0, 0) / 1000, false);
        compare(row.dayDelta, 2);
        compare(row.relative, "Pasado mañana");
        compare(row.difference, "+26 h");
    }

    function test_a_report_is_valid_until_the_first_offset_change() {
        const report = { local: Object.assign({}, here, { nextChange: 5000 }), zones: [zone("A/B", 0, { nextChange: 3000 }), zone("C/D", 0, { nextChange: null })] };
        compare(Model.validUntil(report), 3000);
        verify(!Model.isStale(report, 2999));
        verify(Model.isStale(report, 3000));
        verify(Model.isStale(null, 0));
        compare(Model.validUntil({ local: here, zones: [] }), Infinity);
        verify(!Model.isStale({ local: here, zones: [] }, 4e12));
    }

    function test_minutes_align_to_the_clock() {
        compare(Model.msToNextMinute(60000 * 7), 60020);
        compare(Model.msToNextMinute(60000 * 7 + 59990), 30);
        verify(Model.msToNextMinute(123456) > 0 && Model.msToNextMinute(123456) <= 60020);
    }

    function test_the_zone_preference_is_clean() {
        compare(Model.sanitise(undefined).length, 0);
        compare(Model.sanitise(["Europe/Madrid", "Europe/Madrid", "../etc/passwd", "/abs", 7, null, "a b", "Asia/Kolkata"]).join(), "Europe/Madrid,Asia/Kolkata");
        compare(Model.add(["Europe/Madrid"], "Asia/Kolkata").join(), "Europe/Madrid,Asia/Kolkata");
        compare(Model.add(["Europe/Madrid"], "Europe/Madrid").length, 1);
        compare(Model.add(["Europe/Madrid"], "../x").length, 1);
        compare(Model.remove(["A/B", "C/D"], "A/B").join(), "C/D");
        const many = Array.from({ length: 20 }, (_, i) => `Etc/GMT+${i}`);
        compare(Model.sanitise(many).length, 12);
        verify(Model.isFull(many));
        compare(Model.add(many.slice(0, 12), "Europe/Madrid").length, 12);
    }

    function test_add_outcomes_say_why() {
        compare(Model.addOutcome(["A/B"], "C/D"), "added");
        compare(Model.addOutcome(["A/B"], "A/B"), "duplicate");
        compare(Model.addOutcome(["A/B"], "../x"), "invalid");
        const many = Array.from({ length: 12 }, (_, i) => `Etc/GMT+${i}`);
        compare(Model.addOutcome(many, "Europe/Madrid"), "full");
        compare(Model.addOutcome(many, many[0]), "duplicate");
    }

    function test_day_key_follows_local_midnight() {
        compare(Model.dayKey(new Date(2026, 11, 19, 23, 59).getTime()), "2026-12-19");
        compare(Model.dayKey(new Date(2026, 11, 20, 0, 0).getTime()), "2026-12-20");
        verify(Model.dayKey(new Date(2026, 0, 5).getTime()) !== Model.dayKey(new Date(2026, 1, 5).getTime()));
    }

    function test_helper_arguments() {
        compare(Model.searchArguments("  madrid ").join("|"), "search|madrid");
        compare(Model.searchArguments("  ").length, 0);
        compare(Model.nowArguments(["Europe/Madrid", "x y"]).join("|"), "now|Europe/Madrid");
        compare(Model.convertArguments("14:00", ["Europe/Madrid"]).join("|"), "convert|14:00|Europe/Madrid");
        compare(Model.convertArguments("7:05", []).join("|"), "convert|7:05");
        for (const bad of ["25:00", "7:5", "", "abc", "12:60", "1200"])
            compare(Model.convertArguments(bad, ["Europe/Madrid"]).length, 0, bad);
    }

    function test_helper_output_is_data() {
        compare(Model.parseReport("not json"), null);
        compare(Model.parseReport("[1]"), null);
        compare(Model.parseReport('{"epoch":5}').epoch, 5);
        const found = Model.parseResults('{"results":[{"zone":"Europe/Madrid","city":"Madrid","country":"Spain","detail":"","region":"Europe"},{"zone":"../x"}]}');
        compare(found.length, 1);
        compare(Model.resultDetail(found[0]), "Spain · Europe");
        compare(Model.parseResults("nope").length, 0);
        compare(Model.parseQuery('{"query":" madrid ","results":[]}'), "madrid");
        compare(Model.parseQuery('{"results":[]}'), "");
        compare(Model.parseQuery("nope"), "");
    }
}
