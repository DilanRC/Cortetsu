import QtQuick
import QtTest
import "../../../modules/center/CenterNav.js" as Nav

TestCase {
    name: "CenterNav"

    function test_every_section_has_its_own_letter_and_file() {
        const letters = Nav.all().map(entry => entry.letter);
        compare(new Set(letters).size, letters.length);
        compare(new Set(Nav.all().map(entry => entry.file)).size, letters.length);
        for (const entry of Nav.all())
            compare(Nav.sectionForLetter(entry.letter.toLowerCase()), entry.id);
        compare(Nav.sectionForLetter("u").tab, "updates");
        verify(Nav.all().every(entry => entry.letter !== "U"), "U is not a section's");
        compare(Nav.sectionForLetter("Z"), "");
        verify(!Nav.all().some(entry => entry.ids.includes("INT-PERS-01")), "Wallhaven lives in Orbital");
    }

    function test_groups_keep_every_section_once() {
        const listed = Nav.groups().reduce((all, group) => all.concat(group.sections.map(entry => entry.id)), []);
        compare(listed, Nav.all().map(entry => entry.id));
    }

    function test_back_returns_filters_and_position() {
        let history = Nav.start("github");
        history = Nav.remember(history, { filter: "mine", y: 240 });
        history = Nav.visit(history, { section: "vercel", view: "deployment", id: "dpl_1" });
        verify(Nav.canBack(history) && !Nav.canForward(history));
        history = Nav.step(history, -1);
        compare(Nav.current(history).ref.section, "github");
        compare(Nav.current(history).state.y, 240);
        verify(Nav.canForward(history));
        // A new road drops the one ahead.
        history = Nav.visit(history, "tasks");
        verify(!Nav.canForward(history));
        compare(history.entries.length, 2);
    }

    function test_going_where_one_is_does_nothing() {
        const history = Nav.start({ section: "github", view: "repo", repo: "a/b" });
        compare(Nav.visit(history, { repo: "a/b", view: "repo", section: "github" }), history);
        compare(Nav.step(history, -1).index, 0);
        compare(Nav.step(history, 5).index, 0);
    }

    function test_the_history_does_not_grow_forever() {
        let history = Nav.start("home");
        for (let i = 0; i < 200; ++i)
            history = Nav.visit(history, { section: "github", view: "item", number: i });
        compare(history.entries.length, 50);
        compare(Nav.current(history).ref.number, 199);
    }

    function test_a_ref_from_outside_is_cleaned() {
        compare(Nav.cleanRef("nada").section, "home");
        compare(Nav.cleanRef(null).section, "home");
        const ref = Nav.cleanRef({ section: "github", view: "repo", repo: "a/b", evil: { x: 1 }, list: [1] });
        compare(Object.keys(ref).sort(), ["repo", "section", "view"]);
    }

    function test_escape_goes_up_and_then_out() {
        compare(Nav.parent({ section: "github", view: "run", id: 3 }).section, "github");
        compare(Nav.parent({ section: "github" }), null);
    }

    function test_search_ignores_accents_and_case() {
        compare(Nav.matching("PRONOSTICO")[0].id, "weather");
        compare(Nav.matching("cve")[0].id, "security");
        compare(Nav.matching("  ").length, 0);
    }

    function test_status_always_has_words() {
        for (const code of ["", "auth_required", "scope_missing", "missing_tool", "offline", "failed"])
            verify(Nav.status(true, code, 0).text.length > 0);
        compare(Nav.status(false, "failed", 3).text, "Apagada");
        compare(Nav.status(true, "", 1).text, "1 aviso");
    }
}
