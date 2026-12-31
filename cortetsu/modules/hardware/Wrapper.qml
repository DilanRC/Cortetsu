pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../theme"

Item {
    id: root

    required property ShellScreen screen
    required property var screenState
    // False while its window is on a workspace nobody sees: it stops measuring.
    property bool seen: true

    readonly property bool shouldBeActive: screenState?.cortetsuState?.hardware ?? false

    visible: shouldBeActive
    opacity: shouldBeActive ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Loader {
        id: contentLoader
        anchors.fill: parent
        active: root.shouldBeActive || item !== null

        // By URL: compiled when it first opens, or by WarmUp once the shell is up.
        onLoaded: Qt.callLater(root.present)
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), {
            screen: root.screen,
            screenState: Qt.binding(() => root.screenState),
            hardwareVisible: Qt.binding(() => root.shouldBeActive && root.seen)
        })
    }

    // Also from onLoaded: opened while WarmUp is still compiling it, the
    // content arrives later. callLater keeps it to one call.
    function present(): void {
        if (shouldBeActive)
            contentLoader.item?.openHardware();
    }
    onShouldBeActiveChanged: if (shouldBeActive) Qt.callLater(root.present)
}
