import QtQuick
import QtTest
import "../../../components"

// A tab chosen by something else changes the view, never the keyboard.
TestCase {
    id: test
    name: "TabBarFocus"
    when: windowShown
    visible: true
    width: 400
    height: 200

    FocusScope {
        anchors.fill: parent
        focus: true
        Item { id: desk; objectName: "desk"; width: 10; height: 10; focus: true; activeFocusOnTab: true }
        CortetsuTabBar {
            id: bar
            y: 40
            width: 360
            model: [{ label: "Uno" }, { label: "Dos" }, { label: "Tres" }]
            onSelected: index => currentIndex = index
        }
    }

    function test_chosenFromOutside(): void {
        desk.forceActiveFocus();
        bar.currentIndex = 2;
        wait(20);
        compare(test.Window.activeFocusItem, desk);
    }
    function test_keysMoveInside(): void {
        bar.currentIndex = 0;
        desk.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(bar.activeFocus);
        keyClick(Qt.Key_Right);
        compare(bar.currentIndex, 1);
        verify(bar.activeFocus);
        keyClick(Qt.Key_Right);
        compare(bar.currentIndex, 2);
        keyClick(Qt.Key_Backtab);
        compare(test.Window.activeFocusItem, desk);
    }
}
