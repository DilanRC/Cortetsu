pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../.."
import "../../../theme"
import "../../HubMetrics.js" as HubMetrics

Item {
    id: root

    required property ShellScreen screen
    required property real offsetScale

    readonly property alias content: content
    readonly property alias nexus: nexus
    readonly property real nonAnimWidth: children.find(c => c.shouldBeActive)?.implicitWidth ?? content.implicitWidth
    readonly property real nonAnimHeight: children.find(c => c.shouldBeActive)?.implicitHeight ?? content.implicitHeight
    readonly property Item current: content.item?.current ?? null
    readonly property bool isDetached: detachedMode.length > 0
    readonly property bool pointerInside: popupHover.hovered && bottomAttached && hasCurrent && !closing

    property alias currentName: popoutState.currentName
    property alias hasCurrent: popoutState.hasCurrent
    property real currentCenter
    property string detachedMode
    property string queuedMode
    property bool bottomAttached
    // A tray menu opened by a click (or the Menu key) behaves like a native
    // menu: it takes the keys typed on the Hub (arrows, Enter, Escape), the
    // pointer leaving does not close it and a click outside does (focus grab).
    // One opened by hover does none of that, so resting the pointer on the
    // tray never captures typing. Cleared when it closes.
    property bool keyboardHeld
    readonly property bool holdsKeyboard: hasCurrent && (keyboardHeld || currentName === "wirelesspassword")
    property bool closing
    // The popout that stays, as { name, anchor }, or null. Another one opened
    // by hover takes its place while the pointer is on it; then it comes back.
    property var pin: null
    readonly property bool pinned: pin !== null && bottomAttached && pin.name === currentName
    // Something else needs the room (a fullscreen window, a side panel): the
    // pinned one waits. Written by ContentWindow.
    property bool suspended: false
    // The Hub's thickness in its density (HubMetrics.js). Keep an intentional
    // 12 px handoff gap above it so the popup window never overlaps the
    // trigger and steals hover.
    property real bottomOffset: HubMetrics.of(CortetsuConfig.hubCompactOn(root.screen), CortetsuDesign.rowHeight).hub
        + CortetsuDesign.spacingStandard
    property real bottomRightMargin: 4
    property real bottomAnchorCenter: -1
    // Where this screen's Hub sits (HubAnchor.js); set by the Hub on open.
    property string hubAnchor: "bottom-center"

    // Content crossfade and the detached size morph. It used to start at 0
    // and only took a value after the first detach.
    readonly property int animLength: CortetsuDesign.motionStandardMs

    function cancelClose(): void {
        closeTimer.stop();
        closing = false;
    }

    function detach(mode: string): void {
        cancelClose();
        keyboardHeld = false;
        hasCurrent = true;
        bottomAttached = false;
        bottomAnchorCenter = -1;
        if (mode === "winfo") {
            queuedMode = "";
            detachedMode = mode;
        } else {
            queuedMode = mode;
            detachedMode = "any";
        }
        focus = true;
    }

    function togglePin(): void {
        if (pinned)
            pin = null;
        else if (hasCurrent && bottomAttached && !closing)
            pin = { name: currentName, anchor: bottomAnchorCenter };
    }

    function showPin(): void {
        cancelClose();
        keyboardHeld = false;
        detachedMode = "";
        bottomAnchorCenter = pin.anchor;
        bottomAttached = true;
        currentName = pin.name;
        hasCurrent = true;
    }

    // Closes the pinned one too, or only `name` when there is nothing left to show in it.
    function release(name = ""): void {
        if (!name || pin?.name === name)
            pin = null;
        if (!name || currentName === name)
            close();
    }

    onSuspendedChanged: {
        if (suspended && pinned)
            close();
        else if (!suspended && pin && (!hasCurrent || closing))
            showPin();
    }

    function close(): void {
        if (pin && !suspended) {
            if (!pinned || closing)
                showPin();
            return;
        }
        if (bottomAttached && hasCurrent) {
            if (!closing) {
                closing = true;
                closeTimer.restart();
            }
            return;
        }
        hasCurrent = false;
        currentName = "";
        detachedMode = "";
        bottomAttached = false;
        bottomAnchorCenter = -1;
        keyboardHeld = false;
    }

    Timer {
        id: closeTimer
        interval: CortetsuDesign.motionFastMs
        repeat: false
        onTriggered: {
            root.hasCurrent = false;
            root.currentName = "";
            root.detachedMode = "";
            root.bottomAttached = false;
            root.bottomAnchorCenter = -1;
            root.closing = false;
            root.keyboardHeld = false;
        }
    }

    // Never writes `hasCurrent`: Qt 6.12.1 can lose the storage of a live
    // object's properties (QTBUG-152364), and a handler that puts back the
    // value it watches then runs until the stack ends. Whoever closes an
    // attached popout calls close(), which keeps its anchor for the fade.
    onHasCurrentChanged: {
        if (hasCurrent) {
            cancelClose();
            root.forceActiveFocus();
            Qt.callLater(() => root.forceActiveFocus());
            return;
        }
        bottomAttached = false;
        bottomAnchorCenter = -1;
    }

    onPointerInsideChanged: {
        if (pointerInside)
            CortetsuShellState.enterAttachedPopup(root);
        else
            CortetsuShellState.leaveAttachedPopup(root);
    }

    Component.onDestruction: CortetsuShellState.leaveAttachedPopup(root)

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight
    focus: hasCurrent

    HoverHandler {
        id: popupHover
        enabled: root.hasCurrent && root.bottomAttached && !root.closing
    }

    Keys.onEscapePressed: {
        // The password dialog backs out to the network list instead of
        // closing every popout. Content.current is the loaded popout item.
        const dialog = currentName === "wirelesspassword" ? content.item?.current : null;
        if (dialog?.closeDialog) {
            dialog.closeDialog();
            return;
        }
        close();
    }

    Keys.onPressed: event => {
        if (currentName === "wirelesspassword")
            event.accepted = false;
    }

    PopoutState {
        id: popoutState
        screen: root.screen
        keyboardHeld: root.keyboardHeld
        onDetachRequested: mode => root.detach(mode)
        pinned: root.pinned
        onCloseRequested: root.close()
        onPinRequested: root.togglePin()
        onReleaseRequested: name => root.release(name)
    }

    Comp {
        id: content
        shouldBeActive: root.hasCurrent && !root.detachedMode
        anchors.fill: parent
        // By URL: compiled by WarmUp once the shell is up, or by the first popout.
        Component.onCompleted: setSource(Qt.resolvedUrl("Content.qml"), { popouts: popoutState })
    }

    Comp {
        id: nexus
        shouldBeActive: root.detachedMode === "any"
        anchors.centerIn: parent
        Component.onCompleted: setSource(Qt.resolvedUrl("CortetsuDetachedPopup.qml"), {
            mode: Qt.binding(() => root.queuedMode),
            popouts: root
        })
    }

    // The placement reads the final size, so an attached popup snaps to it;
    // animating it there would grow the popup off its icon.
    // design-lint: allow motion-layout-property: a detached popup morphs into the next mode instead of swapping
    Behavior on implicitWidth {
        enabled: !root.bottomAttached
        NumberAnimation { duration: root.animLength; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
    }
    // design-lint: allow motion-layout-property: same morph as the width, only while the popup is opening
    Behavior on implicitHeight {
        enabled: !root.bottomAttached && root.offsetScale < 1
        NumberAnimation { duration: root.animLength; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
    }

    component Comp: Loader {
        id: comp
        property bool shouldBeActive
        active: false
        opacity: 0
        states: State {
            name: "active"
            when: comp.shouldBeActive
            PropertyChanges { comp.opacity: 1; comp.active: true }
        }
        transitions: [
            Transition {
                from: ""; to: "active"
                SequentialAnimation {
                    PropertyAction { property: "active" }
                    NumberAnimation { property: "opacity"; duration: comp.parent.animLength; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
                }
            },
            Transition {
                from: "active"; to: ""
                SequentialAnimation {
                    NumberAnimation { property: "opacity"; duration: comp.parent.animLength; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
                    PropertyAction { property: "active" }
                }
            }
        ]
    }
}
