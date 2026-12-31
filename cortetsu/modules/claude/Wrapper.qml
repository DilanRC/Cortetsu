pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../theme"

Item {
    id: root

    required property ShellScreen screen
    required property var screenState

    readonly property bool shouldBeActive: screenState?.cortetsuState?.claude ?? false

    visible: opacity > 0
    opacity: shouldBeActive ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    // A corner, not the screen: what the question is about stays in sight.
    Loader {
        id: contentLoader
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: CortetsuDesign.spacingSection
        anchors.bottomMargin: 88
        width: Math.min(480, parent.width - CortetsuDesign.spacingSection * 2)
        height: Math.min(620, parent.height - 88 - CortetsuDesign.spacingSection)
        active: root.shouldBeActive || item !== null
        // By URL: compiled when it first opens, or by WarmUp once the shell is up.
        onLoaded: Qt.callLater(root.present)
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), {
            screenState: Qt.binding(() => root.screenState)
        })
    }

    // Also from onLoaded: opened while WarmUp is still compiling it, the
    // content arrives later. callLater keeps it to one call.
    function present(): void {
        if (shouldBeActive)
            contentLoader.item?.openSurface();
    }
    onShouldBeActiveChanged: if (shouldBeActive) Qt.callLater(root.present)
}
