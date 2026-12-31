pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../theme"

Item {
    id: root

    required property ShellScreen screen
    required property var screenState

    readonly property bool shouldBeActive:
        screenState?.cortetsuState?.clipboard ?? false

    visible: shouldBeActive
    opacity: shouldBeActive ? 1 : 0
    scale: shouldBeActive ? 1 : 0.985
    transformOrigin: Item.Center

    Behavior on opacity {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    /*
     * Only the desktop scrim is translucent. Content.qml owns a fully opaque
     * adaptive dark panel, so bright wallpapers cannot bleed through it.
     */
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(CortetsuDesign.colorScrim, 0.17)
        visible: root.shouldBeActive
    }

    Process {
        id: imageCopyProcess
    }

    // Enter: paste once the keyboard is back with the window underneath.
    property var pendingPaste: null
    // One that did not happen at once does not wait for the next surface.
    onPendingPasteChanged: if (pendingPaste) pasteExpiry.restart()
    Timer {
        id: pasteExpiry
        interval: 500
        onTriggered: root.pendingPaste = null
    }
    Window.onActiveChanged: if (!Window.active && pendingPaste) pasteDelay.restart()

    // ponytail: this window losing the keyboard is the last thing seen from
    // here; the one underneath takes it right after, and keys sent in between
    // are lost (nested test). The text is already copied if it ever is short.
    Timer {
        id: pasteDelay
        interval: 60
        onTriggered: {
            const paste = root.pendingPaste;
            root.pendingPaste = null;
            if (paste && !root.shouldBeActive)
                CortetsuHypr.pasteHere(paste.image);
        }
    }

    Loader {
        id: contentLoader

        anchors.fill: parent

        /*
         * No hidden clipboard tree: closing the drawer destroys FileView,
         * ListView and image preview delegates. The Clipse listener remains
         * the lightweight history backend for the whole session.
         */
        active: root.shouldBeActive

        // By URL: compiled when it first opens, or by WarmUp once the shell is up.
        onLoaded: Qt.callLater(root.present)
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), {
            screen: root.screen,
            screenState: Qt.binding(() => root.screenState),
            clipboardVisible: Qt.binding(() => root.shouldBeActive),
            imageCopy: imageCopyProcess,
            requestPaste: image => root.pendingPaste = { image }
        })
    }

    // Also from onLoaded: opened while WarmUp is still compiling it, the
    // content arrives later. callLater keeps it to one call.
    function present(): void {
        if (shouldBeActive)
            contentLoader.item?.openClipboard();
    }
    onShouldBeActiveChanged: if (shouldBeActive) {
        pendingPaste = null;
        Qt.callLater(root.present);
    }
}
