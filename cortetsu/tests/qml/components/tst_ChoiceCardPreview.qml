import QtQuick
import QtTest
import "../../../components"

// CortetsuChoiceCard with and without a preview (the variant pickers use
// one; the scheme cards do not and keep their height).
TestCase {
    name: "ChoiceCardPreview"
    when: windowShown
    visible: true
    width: 400
    height: 400

    Component {
        id: plain
        CortetsuChoiceCard { width: 200; title: "Esquema"; subtitle: "oscuro" }
    }
    Component {
        id: withPreview
        CortetsuChoiceCard {
            width: 200
            title: "Variante"
            subtitle: "Un detalle algo largo que explica la elección y ocupa dos líneas"
            subtitleWraps: true
            Rectangle { objectName: "sample"; width: 180; height: 90 }
        }
    }

    function test_without_a_preview_it_is_the_scheme_card() {
        const card = createTemporaryObject(plain, this);
        verify(!card.hasPreview);
        compare(card.implicitHeight, 116);
    }

    function test_a_preview_sits_above_the_title_and_sizes_the_card() {
        const card = createTemporaryObject(withPreview, this);
        verify(card.hasPreview, "the child went to the preview slot");
        const sample = findChild(card, "sample");
        verify(sample.parent !== card, "not a direct child of the card");
        verify(card.implicitHeight > 90 + 30, `the card grows with its preview (${card.implicitHeight})`);
        verify(sample.mapToItem(card, 0, 0).y < card.height / 2, "the preview is at the top");
    }
}
