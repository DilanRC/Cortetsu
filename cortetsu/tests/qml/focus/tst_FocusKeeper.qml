import QtQuick
import QtTest
import "../../../components"

// The control that had the keyboard goes away: its neighbour takes it.
TestCase {
    id: test
    name: "FocusKeeper"
    when: windowShown
    visible: true
    width: 700
    height: 600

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

    // A list filtered by what is typed, as the real ones are: the rows are
    // built from what is left, and with none a message offers the way out.
    readonly property var all: ["a", "b", "c", "d"]
    property var shown: []
    // "ready" | "loading" | "error"
    property string state: "ready"
    Item {
        id: finder
        x: 400
        width: 300
        height: 600
        Column {
            width: parent.width
            spacing: 8
            Repeater {
                model: test.state === "ready" ? test.shown : []
                delegate: CortetsuListRow {
                    required property string modelData
                    objectName: "row-" + modelData
                    width: 300
                    title: modelData
                }
            }
            CortetsuStateMessage {
                width: parent.width
                visible: test.state !== "ready" || test.shown.length === 0
                kind: test.state === "ready" ? "empty" : test.state
                title: "Nada que mostrar"
                actionLabel: test.state === "error" ? "Reintentar" : "Borrar filtro"
                onActivated: {
                    if (test.state === "error")
                        test.state = "loading";
                    else
                        test.shown = test.all;
                }
            }
        }
        FocusKeeper { area: finder }
    }

    function on(): string { return test.Window.activeFocusItem?.objectName ?? ""; }
    function startAt(name: string): void {
        test.state = "ready";
        test.shown = test.all;
        tryVerify(() => findChild(finder, "row-d")?.y > 0, 1000, "laid out");
        findChild(finder, "row-" + name).forceActiveFocus();
        compare(on(), "row-" + name);
    }

    function test_filterTakesTheRowAndGivesItBack(): void {
        startAt("c");
        test.shown = ["a", "b", "d"];
        tryVerify(() => ["row-b", "row-d"].includes(on()), 1000, "a neighbour of the row filtered out");
        const neighbour = on();
        test.shown = test.all;
        wait(200);
        verify(["row-c", neighbour].includes(on()), `the same row or the neighbour it moved to, not ${on()}`);
    }
    function test_filteredToNothingAndOut(): void {
        startAt("c");
        test.shown = [];
        tryVerify(() => on() === "stateAction", 1000, "the way out of an empty list");
        test.Window.activeFocusItem.clicked();
        tryVerify(() => on().startsWith("row-"), 1000, "a row of the list again");
    }
    function test_failedRetriedAndTheRowIsGone(): void {
        startAt("c");
        test.state = "error";
        tryVerify(() => on() === "stateAction", 1000, "Reintentar");
        test.Window.activeFocusItem.clicked();
        compare(test.state, "loading");
        wait(200);
        test.shown = ["a", "b", "d"];
        test.state = "ready";
        tryVerify(() => ["row-a", "row-b", "row-d"].includes(on()), 1000, `a row that is there, not «${on()}»`);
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
