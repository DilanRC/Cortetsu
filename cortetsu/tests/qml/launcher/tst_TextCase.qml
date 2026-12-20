import QtQuick
import QtTest
import "../../../modules/launcher/services/TextCase.js" as TextCase

// The launcher's `>caso texto` mode: eight spellings of the same words.
TestCase {
    name: "TextCase"

    function values(text) {
        const out = {};
        TextCase.variants(text).forEach(row => { out[row.id] = row.value; });
        return out;
    }

    function test_all_eight_cases_of_plain_words() {
        const v = values("hola mundo cruel");
        compare(TextCase.variants("hola mundo cruel").map(row => row.id),
                ["upper", "lower", "title", "camel", "pascal", "snake", "kebab", "constant"]);
        compare(v.upper, "HOLA MUNDO CRUEL");
        compare(v.lower, "hola mundo cruel");
        compare(v.title, "Hola Mundo Cruel");
        compare(v.camel, "holaMundoCruel");
        compare(v.pascal, "HolaMundoCruel");
        compare(v.snake, "hola_mundo_cruel");
        compare(v.kebab, "hola-mundo-cruel");
        compare(v.constant, "HOLA_MUNDO_CRUEL");
    }

    function test_accents_and_enye() {
        const v = values("niño pequeño ÁRBOL ñandú");
        compare(v.upper, "NIÑO PEQUEÑO ÁRBOL ÑANDÚ");
        compare(v.title, "Niño Pequeño Árbol Ñandú");
        compare(v.camel, "niñoPequeñoÁrbolÑandú");
        compare(v.snake, "niño_pequeño_árbol_ñandú");
        compare(v.constant, "NIÑO_PEQUEÑO_ÁRBOL_ÑANDÚ");
    }

    function test_decomposed_accent_joins_its_letter() {
        const v = values("ñandú más");
        compare(v.snake, "ñandú_más");
    }

    function test_mixed_separators() {
        const v = values("  foo-bar_baz.qux  /  mañana\tsí ");
        compare(v.kebab, "foo-bar-baz-qux-mañana-sí");
        compare(v.camel, "fooBarBazQuxMañanaSí");
        compare(v.upper, "FOO-BAR_BAZ.QUX  /  MAÑANA\tSÍ");
    }

    function test_existing_identifiers_are_split() {
        compare(values("fooBarBaz").snake, "foo_bar_baz");
        compare(values("XMLHttpRequest").kebab, "xml-http-request");
        compare(values("HOLA_MUNDO").pascal, "HolaMundo");
        compare(values("user2Name").snake, "user2_name");
        compare(values("version 2 final").constant, "VERSION_2_FINAL");
    }

    function test_empty_and_symbol_only_text() {
        compare(TextCase.variants("").length, 0);
        compare(TextCase.variants("   ").length, 0);
        compare(TextCase.variants(undefined).length, 0);
        // Symbols have a case-less spelling only: no identifier rows.
        compare(TextCase.variants("-- ?!").map(row => row.id), ["upper", "lower"]);
    }

    function test_huge_text_gives_no_rows() {
        compare(TextCase.variants("a".repeat(8192)).length, 8);
        compare(TextCase.variants("a".repeat(8193)).length, 0);
        verify(TextCase.tooLong(" " + "a".repeat(8193)));
        verify(!TextCase.tooLong("hola"));
    }
}
