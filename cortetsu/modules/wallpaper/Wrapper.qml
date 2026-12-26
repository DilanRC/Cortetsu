pragma ComponentBehavior: Bound

import ".."
import QtQuick
import Quickshell
import "../../theme"

Item {
    id: root
    required property var screen
    required property var screenState
    readonly property bool shouldBeActive: screenState?.cortetsuState?.wallpaperManager ?? false
    readonly property bool presentationReady: contentLoader.item?.presentationReady ?? false

    // The manager must remain discoverable even when the catalog is empty or
    // an image is still loading. Content.qml owns the honest empty state.
    visible: opacity > 0.001
    opacity: shouldBeActive ? 1 : 0
    scale: shouldBeActive ? 1 : 0.96
    transformOrigin: Item.Center

    Behavior on opacity { NumberAnimation { duration: CortetsuDesign.wallUtilityPanelMotionMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }
    Behavior on scale { NumberAnimation { duration: CortetsuDesign.wallUtilityPanelMotionMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }

    Loader {
        id: contentLoader
        anchors.fill: parent
        active: root.shouldBeActive || root.opacity > 0.001
        // By URL: compiled when it first opens, or by WarmUp once the shell is up.
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), {
            screen: root.screen,
            screenState: Qt.binding(() => root.screenState)
        })
    }

    onShouldBeActiveChanged: {
        if (shouldBeActive) {
            Qt.callLater(() => contentLoader.item?.openManager());
        } else {
            contentLoader.item?.closeManager();
            CortetsuWallpapers.stopPreview();
        }
    }
}
