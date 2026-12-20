import QtQuick
import QtTest
import "../../../modules/launcher/services/CalcHistory.js" as CalcHistory

// The calculator history: newest first, one per expression, at most twenty.
TestCase {
    name: "CalcHistory"

    function test_newest_first_and_repeat_moves_to_top() {
        let list = CalcHistory.remember([], "1+1", "2");
        list = CalcHistory.remember(list, "2^10", "1024");
        list = CalcHistory.remember(list, "1+1", "2");
        compare(list.map(e => e.expression), ["1+1", "2^10"]);
    }

    function test_same_expression_keeps_the_latest_result() {
        let list = CalcHistory.remember([], "usd to eur", "0.90");
        list = CalcHistory.remember(list, "usd to eur", "0.92");
        compare(list.length, 1);
        compare(list[0].result, "0.92");
    }

    function test_bounded_to_twenty() {
        let list = [];
        for (let i = 0; i < 30; i++)
            list = CalcHistory.remember(list, `${i}+1`, String(i + 1));
        compare(list.length, 20);
        compare(list[0].expression, "29+1");
        compare(list[19].expression, "10+1");
    }

    function test_empty_and_oversized_pairs_are_ignored() {
        const base = CalcHistory.remember([], "1+1", "2");
        compare(CalcHistory.remember(base, "", "2").length, 1);
        compare(CalcHistory.remember(base, "  ", "2").length, 1);
        compare(CalcHistory.remember(base, "3+3", "").length, 1);
        compare(CalcHistory.remember(base, "3+3", undefined).length, 1);
        compare(CalcHistory.remember(base, "x".repeat(513), "1").length, 1);
        compare(CalcHistory.remember(base, " 3+3 ", " 6 ")[0].expression, "3+3");
    }

    function test_parse_survives_damage() {
        compare(CalcHistory.parse("").length, 0);
        compare(CalcHistory.parse("{").length, 0);
        compare(CalcHistory.parse('{"a":1}').length, 0);
        const list = CalcHistory.parse(JSON.stringify([
            { expression: "1+1", result: "2" }, 7, null, { expression: "x" },
            { expression: "1+1", result: "3" }, { expression: "2*2", result: "4" }]));
        // Newest first: the first "1+1" is the one on file, the later one is older.
        compare(list.map(e => `${e.expression}=${e.result}`), ["1+1=2", "2*2=4"]);
    }

    function test_parse_caps_a_long_file() {
        const raw = [];
        for (let i = 0; i < 50; i++)
            raw.push({ expression: `${i}*1`, result: String(i) });
        const list = CalcHistory.parse(JSON.stringify(raw));
        compare(list.length, 20);
        compare(list[0].expression, "0*1");
    }

    function test_qalc_errors_and_warnings_are_not_kept() {
        const base = CalcHistory.remember([], "1+1", "2");
        compare(CalcHistory.remember(base, "1/0", "error: division by zero").length, 1);
        compare(CalcHistory.remember(base, "5 apples", "warning: unknown unit\n5").length, 1);
        compare(CalcHistory.parse(JSON.stringify([{ expression: "1/0", result: "error: x" }])).length, 0);
    }

    function test_same_top_entry_returns_the_same_list() {
        const base = CalcHistory.remember(CalcHistory.remember([], "1+1", "2"), "2+2", "4");
        verify(CalcHistory.remember(base, "2+2", "4") === base);
        verify(CalcHistory.remember(base, "1+1", "2") !== base);
        verify(CalcHistory.remember(base, "2+2", "5") !== base);
    }
}
