import QtQuick
import QtTest
import "../../../modules"

// Qt delivers `entered` on the next icon before `exited` on the last one.
// The late exit must not cancel the dwell the new icon started.
TestCase {
    id: testCase
    name: "HoverSurfaceController"

    Component {
        id: controllerComponent
        CortetsuHoverSurfaceController { openDelay: 20; closeDelay: 20 }
    }

    function test_late_exit_of_the_previous_icon_keeps_the_new_dwell() {
        const controller = createTemporaryObject(controllerComponent, testCase);
        const opened = [];
        let closed = 0;
        controller.openRequested.connect((screen, mode) => opened.push(mode));
        controller.closeRequested.connect(() => closed += 1);
        const screen = {};

        controller.enterTrigger("menu-a");
        controller.enterTrigger("menu-b");
        controller.request(screen, "menu-b", 40);
        controller.leaveTrigger("menu-a");
        wait(80);
        compare(opened, ["menu-b"]);
        compare(closed, 0);

        verify(controller.triggerHovered);
        controller.leaveTrigger("menu-b");
        verify(!controller.triggerHovered);
    }

    // From the status island back to a tray icon: the island's exit comes
    // after the icon's enter and must not cancel the icon's dwell.
    function test_late_exit_of_the_status_island_keeps_the_tray_dwell() {
        const controller = createTemporaryObject(controllerComponent, testCase);
        const opened = [];
        controller.openRequested.connect((screen, mode) => opened.push(mode));
        controller.enterTrigger("status");
        controller.enterTrigger("menu-a");
        controller.request({}, "menu-a", 40);
        controller.leaveTrigger("status");
        wait(80);
        compare(opened, ["menu-a"]);
        verify(controller.triggerHovered);
    }
}
