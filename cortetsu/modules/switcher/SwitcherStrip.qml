pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../components"
import "../../theme"

// The strip: one panel on the ink material with a card per window, centred
// on the screen. At most nine cards are in view; a longer list scrolls to keep
// the selection centred. The highlight slides behind the cards; nothing here
// changes the selection by hover, so a still pointer never makes it jump.
CortetsuPopupSurface {
    id: root

    required property var controller
    // The window's width: the strip never exceeds it.
    required property real maxWidth

    readonly property int cardWidth: 176
    readonly property int cardHeight: 156
    readonly property int gap: CortetsuDesign.spacingCompact
    readonly property int pad: CortetsuDesign.spacingStandard
    readonly property int count: root.controller.entries.length
    readonly property int step: root.cardWidth + root.gap
    // Whole cards only: nine at most, fewer on a narrow screen, never a
    // card cut by the panel's edge. The rest scrolls.
    readonly property int inView: Math.max(1, Math.min(9, root.count,
        Math.floor((root.maxWidth - 2 * CortetsuDesign.spacingSpacious - 2 * root.pad + root.gap) / root.step)))
    readonly property real viewportWidth: root.inView * root.step - root.gap
    // The first card in view keeps the selection in the middle and the view
    // on whole cards. Only the cards in view get a capture.
    readonly property int firstInView: Math.max(0, Math.min(root.count - root.inView,
        root.controller.index - Math.floor((root.inView - 1) / 2)))
    readonly property real targetX: root.firstInView * root.step

    implicitWidth: root.viewportWidth + 2 * root.pad
    implicitHeight: root.cardHeight + 2 * root.pad
    popupRadius: CortetsuDesign.radiusSurface

    Component.onCompleted: root.controller.strip = root
    Component.onDestruction: if (root.controller.strip === root) root.controller.strip = null

    // Centres of the cards in view, in window coordinates (`switcher inspect`).
    function cardCentres(): var {
        const centres = [];
        for (let position = 0; position < root.count; ++position) {
            const item = list.itemAtIndex(position);
            if (item) {
                const point = item.mapToItem(null, item.width / 2, item.height / 2);
                centres.push({ index: position, x: Math.round(point.x), y: Math.round(point.y) });
            }
        }
        return centres;
    }

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Cambiar de ventana")

    // Fades in when it is created; with reduced motion the duration is 0.
    NumberAnimation on opacity {
        from: 0
        to: 1
        duration: CortetsuDesign.motionSummonMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: CortetsuDesign.easeOut
    }

    // Clicks on the panel's padding and gaps stay here instead of reaching the
    // window's click-outside; the cards sit above it.
    MouseArea {
        anchors.fill: parent
    }

    ListView {
        id: list

        x: root.pad
        y: root.pad
        width: root.viewportWidth
        height: root.cardHeight
        clip: true
        interactive: false
        orientation: ListView.Horizontal
        spacing: root.gap
        cacheBuffer: 0
        currentIndex: root.controller.index
        highlightFollowsCurrentItem: false
        model: ScriptModel {
            values: root.controller.entries
            objectProp: "address"
        }

        onCountChanged: list.contentX = root.targetX

        Connections {
            target: root
            function onTargetXChanged(): void {
                list.contentX = root.targetX;
            }
        }

        // The first layout and scroll are placed, not animated.
        property bool settled: false
        Component.onCompleted: Qt.callLater(() => list.settled = true)

        Behavior on contentX {
            enabled: list.settled
            NumberAnimation {
                duration: CortetsuDesign.motionStandardMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        highlight: Rectangle {
            width: root.cardWidth
            height: root.cardHeight
            radius: CortetsuDesign.radiusMedium
            color: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.96)
            border.width: 2
            border.color: CortetsuDesign.colorIndicator
            x: list.currentIndex * root.step

            Behavior on x {
                enabled: list.settled
                NumberAnimation {
                    duration: CortetsuDesign.motionStandardMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: CortetsuDesign.easeOut
                }
            }
        }

        delegate: SwitcherCard {
            width: root.cardWidth
            height: root.cardHeight
            focusedMonitor: root.controller.focusedMonitor
            selected: index === root.controller.index
            captured: index >= root.firstInView && index < root.firstInView + root.inView
            onActivated: root.controller.activate(index)
        }

        remove: Transition {
            NumberAnimation {
                property: "opacity"
                to: 0
                duration: CortetsuDesign.motionFastMs
            }
        }

        displaced: Transition {
            NumberAnimation {
                property: "x"
                duration: CortetsuDesign.motionStandardMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }

    // The wheel moves the selection a card per notch; a touchpad's small
    // deltas add up to one. Above the cards, with no buttons of its own, so it
    // sees the wheel and leaves clicks to the cards.
    MouseArea {
        id: wheel

        property real carried: 0

        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: event => {
            wheel.carried += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            while (Math.abs(wheel.carried) >= 120) {
                root.controller.advance(wheel.carried > 0 ? -1 : 1);
                wheel.carried -= wheel.carried > 0 ? 120 : -120;
            }
            event.accepted = true;
        }
    }
}
