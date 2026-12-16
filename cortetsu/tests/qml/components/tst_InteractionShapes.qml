import QtQuick
import QtTest
import "../../../components"
import "../../../theme"

// Expressive shapes belong to the interaction: each control is itself at rest,
// changes while it is used and comes back.
TestCase {
    id: testCase
    name: "InteractionShapes"
    when: windowShown
    visible: true
    width: 400
    height: 300

    Component {
        id: buttonFixture
        CortetsuButton { x: 20; y: 20; width: 160; height: 40; label: "Aplicar"; pill: true }
    }
    Component {
        id: toggleFixture
        CortetsuToggle { x: 20; y: 100 }
    }
    Component {
        id: tabFixture
        CortetsuTab { x: 20; y: 180; index: 0; count: 2; label: "Audio" }
    }

    function test_button_squares_up_while_held() {
        const button = createTemporaryObject(buttonFixture, testCase);
        const surface = findChild(button, "buttonSurface");
        compare(surface.radiusValue, 20);
        mousePress(button);
        tryCompare(surface, "radiusValue", CortetsuDesign.radiusSmall);
        mouseRelease(button);
        tryCompare(surface, "radiusValue", 20);
    }

    function test_button_radius_follows_its_height() {
        const button = createTemporaryObject(buttonFixture, testCase, { height: 32 });
        tryCompare(findChild(button, "buttonSurface"), "radiusValue", 16);
    }

    function test_toggle_knob_stretches_while_held() {
        const toggle = createTemporaryObject(toggleFixture, testCase);
        const knob = findChild(toggle, "toggleThumb");
        compare(knob.stretch, 1);
        mousePress(toggle);
        tryCompare(knob, "stretch", 22 / 18);
        compare(knob.width, 18);
        mouseRelease(toggle);
        tryCompare(knob, "stretch", 1);
    }

    function test_tab_settles_only_when_it_becomes_selected() {
        const built = createTemporaryObject(tabFixture, testCase, { selected: true });
        compare(built.settleScale, 1);
        const tab = createTemporaryObject(tabFixture, testCase);
        let smallest = 1;
        tab.settleScaleChanged.connect(() => smallest = Math.min(smallest, tab.settleScale));
        tab.selected = true;
        tryVerify(() => smallest < 1);
        tryCompare(tab, "settleScale", 1);
        smallest = 1;
        tab.selected = false;
        wait(250);
        compare(smallest, 1);
    }
}
