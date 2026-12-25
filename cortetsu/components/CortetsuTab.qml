pragma ComponentBehavior: Bound

import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool selected: false
    property bool disabled: false
    required property int index
    required property int count
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal activated()
    signal previousRequested()
    signal nextRequested()

    focus: root.selected && !root.disabled
    enabled: !root.disabled
    activeFocusOnTab: true

    Accessible.role: Accessible.PageTab
    Accessible.name: root.label
    Accessible.selected: root.selected
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: if (!root.disabled) root.activated()
    implicitHeight: CortetsuDesign.tabHeight
    // Compact tabs trade side padding for room: a strip with many pages.
    property bool compact: false
    implicitWidth: content.implicitWidth + (root.compact ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard) * 2
    opacity: root.disabled ? 0.46 : 1

    // Press feedback scales the painted content only; the hitbox stays put.
    property real visualScale: root.pressed ? CortetsuDesign.pressScale : 1
    Behavior on visualScale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    // The pill of the tab that has just been chosen settles into place. A tab
    // that is built already selected does not move.
    property real settleScale: 1
    property bool completed: false
    Component.onCompleted: completed = true
    onSelectedChanged: if (completed && selected) settle.restart()
    NumberAnimation {
        id: settle
        target: root
        property: "settleScale"
        from: 0.9
        to: 1
        duration: CortetsuDesign.motionFastMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: CortetsuDesign.easeOut
    }

    CortetsuSurface {
        objectName: "tabSurface"
        scale: root.visualScale * root.settleScale
        anchors.fill: parent
        // A pill in every theme and state: half its height, Kurogane included.
        radiusValue: CortetsuDesign.radiusPill
        active: root.selected
        disabled: root.disabled
        focused: root.activeFocus
        hovered: root.hovered
        pressed: root.pressed
        baseColor: root.selected
            ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.76)
            : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.01)
        hoverColor: root.selected
            ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.88)
            : CortetsuDesign.colorSurfaceGlass
        activeColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.94)
        outlineColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorWashi, 0.86)
            : root.selected
                ? Qt.alpha(CortetsuDesign.colorPrimary, 0.38)
                : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.18)
        outlined: root.activeFocus || root.selected
    }

    Row {
        scale: root.visualScale
        id: content
        anchors.centerIn: parent
        spacing: CortetsuDesign.spacingCompact

        CortetsuIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon.length > 0
            text: root.icon
            fill: root.selected ? 1 : 0
            color: root.selected
                ? CortetsuDesign.colorOnPrimaryContainer
                : CortetsuDesign.colorOnSurfaceVariant
            iconSize: CortetsuTypography.iconSmallPx
        }

        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.selected
                ? CortetsuDesign.colorOnPrimaryContainer
                : CortetsuDesign.colorOnSurfaceVariant
            textSize: CortetsuTypography.labelSmallPx
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.disabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.forceActiveFocus()
        onClicked: root.activated()
    }

    Keys.onEnterPressed: root.activated()
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()
    Keys.onLeftPressed: if (root.index > 0) root.previousRequested()
    Keys.onRightPressed: if (root.index < root.count - 1) root.nextRequested()
}
