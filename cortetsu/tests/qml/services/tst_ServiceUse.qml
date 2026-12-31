import QtQuick
import QtTest
import "../../../modules/desktop"

// ServiceUse gives back every count it takes, also when the asynchronous
// incubation that created it is cut short (see the note in ServiceUse.qml).
TestCase {
    id: test
    name: "ServiceUse"
    when: windowShown

    QtObject {
        id: probe
        property int consumers: 0
    }
    property bool wanted: false
    // Changes of `wanted` seen by an object created next to the ServiceUse.
    property int witnessChanges: 0

    Item {
        width: 100
        height: 100
        Loader {
            id: scene
            active: false
            asynchronous: true
            sourceComponent: Item {
                // Created first, so it exists while the rest still incubates.
                ServiceUse { target: probe; active: test.wanted }
                // Created with it: proves the cut came after both existed.
                QtObject {
                    property bool seen: test.wanted
                    onSeenChanged: test.witnessChanges++
                }
                // Enough to spread the incubation over several frames.
                Repeater {
                    model: 40000
                    delegate: Item {}
                }
            }
        }
    }

    function init(): void {
        scene.active = false;
        test.wanted = false;
        wait(0);
        compare(probe.consumers, 0, "the previous case gave its count back");
        test.witnessChanges = 0;
    }

    function test_completedUseCountsAndGivesBack(): void {
        test.wanted = true;
        scene.active = true;
        tryCompare(scene, "status", Loader.Ready, 30000);
        compare(probe.consumers, 1, "a completed, active use holds one count");
        test.wanted = false;
        compare(probe.consumers, 0, "inactive gives it back");
        test.wanted = true;
        compare(probe.consumers, 1);
        scene.active = false;
        tryCompare(probe, "consumers", 0, 2000, "destruction gives it back");
    }

    // Two views, one per output. One of them opens and closes a hundred
    // times while the other stays, and then its output goes away.
    Component { id: view; Item { property alias shown: use.active; ServiceUse { id: use; target: probe; active: true } } }
    function test_hundredCyclesAndALostOutput(): void {
        const left = view.createObject(test), right = view.createObject(test);
        compare(probe.consumers, 2);
        for (let i = 0; i < 100; i++) {
            right.shown = false;
            right.shown = false;
            compare(probe.consumers, 1, "the view that stays keeps the only source");
            right.shown = true;
            right.shown = true;
            compare(probe.consumers, 2);
        }
        right.destroy();
        tryCompare(probe, "consumers", 1);
        for (let i = 0; i < 100; i++) {
            const extra = view.createObject(test);
            if (i % 2)
                extra.shown = false;
            extra.destroy();
        }
        tryCompare(probe, "consumers", 1);
        left.destroy();
        tryCompare(probe, "consumers", 0, 2000, "no orphans");
    }

    function test_cutIncubationLeavesNoCount(): void {
        scene.active = true;
        verify(scene.status === Loader.Loading, "the scene is still incubating");
        // One incubation slice creates the ServiceUse (it comes first); the
        // rest of the scene keeps the incubation going.
        wait(16);
        verify(scene.status === Loader.Loading, "the cut lands mid-incubation");
        test.wanted = true;
        compare(test.witnessChanges, 1, "the ServiceUse already existed when `active` changed");
        scene.active = false;
        wait(50);
        compare(probe.consumers, 0, "a ServiceUse that never completed holds no count");
    }
}
