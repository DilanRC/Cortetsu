pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../theme"

// The Integrations Center is a guest: its code is loaded by URL when it opens
// and destroyed when it has faded out and what it was doing is done. Closed, only this Item and the place it
// was at (CortetsuShellState.centerHistory) remain.
Item {
    id: root

    required property ShellScreen screen
    required property var screenState

    readonly property bool shouldBeActive: screenState?.cortetsuState?.center ?? false

    // An order of the user still being carried out: closing does not cut it.
    property bool writing: false

    visible: opacity > 0
    opacity: shouldBeActive ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Loader {
        id: loader
        objectName: "centerLoader"
        anchors.fill: parent
        active: root.visible || root.shouldBeActive || root.writing
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), { screenState: root.screenState })
        onLoaded: item.openSurface()
    }
    Connections {
        target: loader.item
        function onWritingChanged(): void { root.writing = loader.item.writing; }
    }
    // Opened again before it had gone: the same window, focused.
    onShouldBeActiveChanged: if (shouldBeActive) Qt.callLater(() => loader.item?.openSurface())
}
