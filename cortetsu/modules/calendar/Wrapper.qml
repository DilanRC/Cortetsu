pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../theme"

Item {
    id: root
    required property var screenState
    readonly property bool shouldBeActive: screenState?.cortetsuState?.calendar ?? false
    property real offsetScale: shouldBeActive ? 0 : 1

    visible: offsetScale < 1
    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    implicitWidth: Math.min(900, parent.width - CortetsuDesign.spacingComfortable * 2)
    implicitHeight: Math.min(660, parent.height - CortetsuDesign.spacingComfortable * 2)
    y: parent.height - implicitHeight - CortetsuDesign.spacingComfortable + offsetScale * (implicitHeight + 24)
    opacity: 1 - offsetScale
    onShouldBeActiveChanged: if (shouldBeActive) {
        content.active = true;
        content.forceActiveFocus();
    }

    Behavior on offsetScale { NumberAnimation { duration: CortetsuDesign.motionStandardMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }

    // Its alarms and Pomodoro belong to shell.qml, so nothing waits for this:
    // by URL, compiled by WarmUp, built on the first opening and kept.
    Loader {
        id: content
        anchors.fill: parent
        active: false
        Component.onCompleted: {
            setSource(Qt.resolvedUrl("Content.qml"), { screenState: Qt.binding(() => root.screenState), focus: true });
            if (root.shouldBeActive)
                active = true;
        }
    }
}
