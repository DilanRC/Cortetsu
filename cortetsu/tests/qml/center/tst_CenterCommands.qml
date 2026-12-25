import QtQuick
import QtTest
import "../../../modules/center/CenterCommands.js" as Commands
import "../../../modules/center/CenterNav.js" as Nav

TestCase {
    name: "CenterCommands"

    function titles(query, off) { return Commands.matching(query, id => id !== off).map(entry => entry.title); }

    function test_each_word_starts_one_of_theirs() {
        compare(titles("desconectar"), ["Desconectar Tailscale", "Desconectar WARP"]);
        compare(titles("conectar tail"), ["Conectar Tailscale"], "«conectar» is not «desconectar»");
        compare(titles("actualizar"), ["Ver las actualizaciones"]);
        compare(titles("cre ta"), ["Crear una tarea"]);
        for (const query of ["", " ", "c", "zzz", "conectar zzz"]) compare(titles(query), [], query);
    }
    function test_nothing_of_a_section_that_is_off() {
        compare(titles("desconectar", "warp"), ["Desconectar Tailscale"]);
    }
    function test_each_one_is_a_place_or_a_plan_never_an_application() {
        for (const entry of Commands.all()) {
            verify(Nav.isSection(entry.section), entry.title);
            verify(!!entry.args !== !!entry.ref, entry.title);
            verify(!(entry.args ?? []).some(word => word.startsWith("-")), entry.title);
            if (entry.ref) compare(Nav.cleanRef(entry.ref), entry.ref, entry.title);
        }
    }
}
