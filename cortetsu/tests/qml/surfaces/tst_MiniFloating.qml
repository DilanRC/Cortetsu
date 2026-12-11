import QtQuick
import QtTest
import "../../../modules/osd"
import "../../../theme"

// The floating variant reads the same values as the capsule (MiniReading).
// Its geometry needs the real fonts and is checked in Quickshell
// (scripts/features/test-cortetsu-osd-variants-runtime.py); here, what it
// shares and what it must not take.
TestCase {
    name: "MiniFloating"
    when: windowShown
    width: 400
    height: 400

    MiniFloating {
        id: slab
        kind: "volume"
        value: 0.5
        maximum: 1
        available: true
        muted: false
    }

    function init() {
        CortetsuDesign.reducedMotion = true;
        slab.kind = "volume";
        slab.value = 0.5;
        slab.maximum = 1;
        slab.available = true;
        slab.muted = false;
        slab.name = "";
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

    function test_shares_the_reading_of_the_capsule() {
        compare(slab.amount, "50%");
        compare(slab.icon, "volume_up");
        compare(slab.Accessible.name, "Volumen: 50%");
        slab.name = "Auriculares";
        compare(slab.Accessible.name, "Auriculares: 50%", "the device stays in the accessible name");
    }

    function test_a_state_has_no_track() {
        slab.kind = "microphone";
        slab.muted = true;
        verify(!find(slab, "osdTrack").visible);
        compare(slab.amount, "Silenciado");
        verify(slab.attention, "a muted microphone asks for attention here too");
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
        verify(!slab.activeFocusOnTab);
        verify(!takesPointer(slab), "no MouseArea or handler inside");
    }
}
