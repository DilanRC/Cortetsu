import QtQuick
import QtTest
import "../../../modules/center/CalendarGrid.js" as Grid
import "../../../modules/center/CenterText.js" as Words

TestCase {
    name: "CalendarGrid"
    readonly property var day: new Date(2026, 11, 24)
    function event(from, to, more) {
        const time = value => new Date(2026, 11, 24, Math.floor(value), Math.round(value % 1 * 60)).toISOString();
        return Object.assign({ id: `${from}`, start: time(from), end: time(to), allDay: false }, more ?? {});
    }

    function test_week_starts_on_monday() {
        compare(Grid.iso(Grid.mondayOf(day)), "2026-12-21");
        compare(Grid.iso(Grid.mondayOf(new Date(2026, 11, 27))), "2026-12-21");
        compare(Grid.days("week", day).map(Grid.iso)[6], "2026-12-27");
        compare(Grid.days("day", day).length, 1);
        compare(Grid.iso(Grid.sheetStart(day)), "2026-11-30");
    }
    function test_overlapping_events_share_the_width() {
        const boxes = Grid.timed([event(9, 11), event(10, 12), event(11, 12), event(15, 16)], day);
        compare(boxes.map(box => box.column), [0, 1, 0, 0]);
        compare(boxes.map(box => box.columns), [2, 2, 2, 1]);
    }
    function test_event_is_cut_at_the_edges_of_the_day() {
        const long = { id: "n", start: new Date(2026, 11, 23, 22).toISOString(), end: new Date(2026, 11, 25, 3).toISOString(), allDay: false };
        const box = Grid.timed([long], day)[0];
        compare(box.from, 0);
        compare(box.to, 1440);
    }
    function test_short_event_keeps_room() { verify(Grid.timed([event(9, 9.05)], day)[0].to >= 9 * 60 + 25); }
    function test_all_day_end_is_exclusive() {
        const trip = { id: "v", start: "2026-12-22", end: "2026-12-24", allDay: true };
        compare(Grid.allDay([trip], day).length, 0);
        compare(Grid.allDay([trip], new Date(2026, 11, 23)).length, 1);
    }
    function test_agenda_skips_empty_days() {
        const out = Grid.agenda([event(9, 10)], new Date(2026, 11, 20), 10);
        compare(out.length, 1);
        compare(Grid.iso(out[0].day), "2026-12-24");
    }
    // The day the clocks change (none in this zone: nothing to look at).
    function test_an_event_is_drawn_at_its_hour_when_the_clock_changes() {
        for (let n = 1; n < 366; n++) {
            const at = new Date(2026, 0, n);
            if (new Date(2026, 0, n + 1) - at === 86400000) continue;
            const one = { id: "h", start: new Date(2026, 0, n, 10).toISOString(), end: new Date(2026, 0, n, 11, 30).toISOString(), allDay: false };
            compare(Grid.timed([one], at)[0].from, 600);
            compare(Grid.timed([one], at)[0].to, 690);
        }
    }
    function test_foreign_markdown_has_no_pictures_or_html() {
        for (const text of ["![x](https://s.invalid/p.png)", "![x][r]\n\n[r]: https://s.invalid/p.png", "![a [b]](https://s.invalid/p.png)", "!!<b>[x](https://s.invalid/p.png)",
                            "<img src='https://s.invalid/p.png'>", "<<b>img src='https://s.invalid/p.png'>", "<video src=x>"]) {
            verify(!Words.markdown(text).includes("!["), text);
            verify(!/<[^\u200b]/.test(Words.markdown(text)), text);
        }
        compare(Words.markdown("Vec<String>").replace(/\u200b/g, ""), "Vec<String>");
        compare(Words.markdown("<details>\nver <https://a.invalid/b>"), "\nver https://a.invalid/b");
    }
    function test_words() {
        const now = Date.UTC(2026, 11, 24, 12);
        compare(Words.ago("2026-12-24T11:59:30Z", now), "ahora");
        compare(Words.ago("2026-12-24T10:00:00Z", now), "hace 2 h");
        compare(Words.ago("2026-12-23T11:00:00Z", now), "ayer");
        compare(Words.ago("nada", now), "");
        // What is still to come, and dates with no hour.
        const noon = new Date(2026, 11, 24, 12).getTime();
        const at = (day, hour, minute) => new Date(2026, 11, day, hour, minute ?? 0).toISOString();
        compare(Words.ago(at(24, 12, 30), noon), "en 30 min");
        compare(Words.ago(at(24, 15), noon), "en 3 h");
        compare(Words.ago(at(25, 8), noon), "mañana");
        compare(Words.ago(at(27, 8), noon), "en 3 días");
        compare(Words.ago("2026-12-24", noon), "hoy");
        compare(Words.ago("2026-12-23", noon), "ayer");
        compare(Words.ago("2026-12-26", noon), "en 2 días");
        compare(Words.ago("2026-12-20", noon), "hace 4 días");
        compare(Words.ago("2027-03-01", noon), "1/3/2027");
        compare(Words.duration(312), "5 min 12 s");
        compare(Words.outcome({ status: "completed", conclusion: "failure" }).tone, "bad");
        compare(Words.outcome({ status: "in_progress", conclusion: null }).text, "En curso");
        compare(Words.deployment("BLOCKED").tone, "bad");
    }
}
