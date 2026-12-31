import QtQuick
import QtTest
import "../../../components"

// The control that had the keyboard goes away: its neighbour takes it.
TestCase {
    id: test
    name: "FocusKeeper"
    when: windowShown
    visible: true
    width: 400
    height: 400

    ListModel { id: rows }
    component Stop: Rectangle { width: 100; height: 30; activeFocusOnTab: true }

    Stop { id: outside; objectName: "outside"; x: 200; focus: true }
    Item {
        id: page
        width: 180
        height: 400
        Column {
            Repeater {
                model: rows
                delegate: Stop { required property string name; objectName: name; required property bool off; required property bool gone; enabled: !off; visible: !gone }
            }
        }
        FocusKeeper { id: keeper; area: page }
    }

    function named(name: string): Item { return test.findChild(page, name); }
    function focused(): string { return test.Window.activeFocusItem?.objectName ?? ""; }
    function init(): void {
        rows.clear();
        for (const name of ["a", "b", "c", "d"])
            rows.append({ name, off: false, gone: false });
        tryVerify(() => named("d").y > 0, 1000, "laid out");
        named("c").forceActiveFocus();
        compare(focused(), "c");
    }

    function test_removedRow(): void {
        rows.remove(2);
        tryVerify(() => focused() === "d", 1000, "the one that took its place");
    }
    function test_removedLastRow(): void {
        named("d").forceActiveFocus();
        rows.remove(3);
        tryVerify(() => focused() === "c", 1000, "the one above");
    }
    function test_removedOneAfterAnother(): void {
        for (let left = 3; left > 0; --left) {
            for (let i = 0; i < rows.count; ++i)
                if (rows.get(i).name === focused()) { rows.remove(i); break; }
            compare(rows.count, left);
            tryVerify(() => focused() !== "", 1000, `${left} left`);
        }
    }
    function test_disabledRow(): void {
        rows.setProperty(2, "off", true);
        tryVerify(() => ["b", "d"].includes(focused()), 3000, "a neighbour that can be used");
        rows.setProperty(2, "off", false);
        compare(focused(), "c", "it was only lent");
    }
    function test_busyRow(): void {
        rows.setProperty(2, "off", true);
        wait(300);
        verify(!["b", "d"].includes(focused()), "the next key is not for its neighbour");
        rows.setProperty(2, "off", false);
        compare(focused(), "c");
        wait(1200);
        compare(focused(), "c");
    }
    function test_lentAndMovedOn(): void {
        rows.setProperty(2, "off", true);
        tryVerify(() => ["b", "d"].includes(focused()), 3000);
        named("a").forceActiveFocus();
        rows.setProperty(2, "off", false);
        wait(120);
        compare(focused(), "a", "who moved on is left alone");
    }
    function test_hiddenRow(): void {
        rows.setProperty(2, "gone", true);
        tryVerify(() => focused() === "d", 1000, "the one that took its place");
    }
    function test_wholePageHidden(): void {
        page.visible = false;
        wait(120);
        page.visible = true;
        compare(focused(), "c");
    }
    function test_movedOnPurpose(): void {
        outside.forceActiveFocus();
        rows.remove(2);
        wait(120);
        compare(focused(), "outside");
    }
    function test_nothingLeft(): void {
        rows.clear();
        wait(120);
        verify(focused() === "" || !named(focused()));
    }
}
