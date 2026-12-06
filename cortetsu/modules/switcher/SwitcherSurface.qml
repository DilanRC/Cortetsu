pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../components/containers"

// The switcher's window: the whole screen, transparent, Overlay layer, with
// the keyboard held Exclusive so the release of Alt reaches `keys`. It is
// mapped while the switcher is open, drawn or not; the strip inside is loaded
// only once the controller says `shown`.
StyledWindow {
    id: window

    required property var controller

    name: "switcher"
    screen: window.controller.screen
    visible: window.controller.open
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    // A click outside the strip dismisses it without changing focus.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: window.controller.cancel()
    }

    // Sized by the strip's own implicit size, centred on the screen.
    Loader {
        anchors.centerIn: parent
        active: window.controller.shown
        sourceComponent: SwitcherStrip {
            controller: window.controller
            maxWidth: window.width
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true

        function grab(): void {
            keys.forceActiveFocus();
        }

        Component.onCompleted: keys.grab()
        Keys.onPressed: event => {
            window.controller.handleKey(event.key, event.modifiers, event.text, event.nativeScanCode);
            event.accepted = true;
        }
        Keys.onReleased: event => {
            // Only the Alt release means anything; a letter's release is ignored.
            if (event.key === Qt.Key_Alt && !event.isAutoRepeat)
                window.controller.handleKey(event.key, event.modifiers, "", event.nativeScanCode);
            event.accepted = true;
        }

        Connections {
            target: window
            function onVisibleChanged(): void {
                if (window.visible)
                    keys.grab();
            }
        }

        Connections {
            target: keys.Window.window
            function onFrameSwapped(): void {
                window.controller.frameSwapped();
            }
        }
    }
}
