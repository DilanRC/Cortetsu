import QtQuick
import QtTest
import "../../../modules/osd"
import "../../../theme"

// The minimal pill reads the same values as the capsule (MiniReading) and is
// its own meter. Its geometry needs the real fonts and is checked in
// Quickshell (scripts/features/test-cortetsu-osd-variants-runtime.py); here,
// the fill, what it shares and what it must not take.
TestCase {
    name: "MiniMinimal"
    when: windowShown
    width: 400
    height: 400

    MiniMinimal {
        id: pill
        kind: "volume"
        value: 0.5
        maximum: 1
        available: true
        muted: false
    }

    function init() {
        CortetsuDesign.reducedMotion = true;
        pill.kind = "volume";
        pill.value = 0.5;
        pill.maximum = 1;
        pill.available = true;
        pill.muted = false;
        pill.name = "";
    }
    function cleanup() { CortetsuDesign.reducedMotion = false; }

    function find(item, name) {
        if (item.objectName === name)
            return item;
        for (const child of item.children) {
            const found = find(child, name);
            if (found)
                return found;
        }
        return null;
    }

    function test_the_pill_fills_with_the_level() {
        const fill = find(pill, "osdTrack");
        tryCompare(fill, "width", pill.height + (pill.width - pill.height) * 0.5);
        pill.value = 1;
        tryCompare(fill, "width", pill.width, 1000, "full at 100%");
        pill.value = 0;
        tryCompare(fill, "visible", false, 1000, "empty at 0%");
    }

    function test_a_state_does_not_fill() {
        pill.kind = "microphone";
        pill.muted = true;
        verify(!find(pill, "osdTrack").visible);
        compare(pill.amount, "Silenciado");
        verify(pill.attention);
    }

    function test_the_width_holds_while_the_level_moves_or_mutes() {
        pill.value = 0.05;
        const width = pill.implicitWidth;
        pill.value = 1.5;
        pill.maximum = 1.5;
        compare(pill.implicitWidth, width, "one width for every level");
        pill.muted = true;
        compare(pill.amount, "Silenciado");
        compare(pill.implicitWidth, width, "muting does not widen it");
        const amount = find(pill, "osdAmount");
        verify(amount.implicitWidth + pill.iconPx <= pill.implicitWidth, "the word fits the width kept for it");
    }

    function test_shares_the_reading_of_the_capsule() {
        compare(pill.Accessible.name, "Volumen: 50%");
        pill.name = "Auriculares";
        compare(pill.Accessible.name, "Auriculares: 50%", "the device stays in the accessible name");
    }

    function takesPointer(item) {
        if (item.acceptedButtons !== undefined || item.acceptedDevices !== undefined)
            return true;
        for (let i = 0; i < item.children.length; i++)
            if (takesPointer(item.children[i]))
                return true;
        return false;
    }

    function test_takes_no_pointer_and_no_focus() {
        verify(!pill.activeFocusOnTab);
        verify(!takesPointer(pill), "no MouseArea or handler inside");
    }
}
