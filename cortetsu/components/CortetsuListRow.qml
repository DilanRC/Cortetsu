import QtQuick
import "../theme"

Item {
    id: root

    // List rows must not race the parent panel for initial keyboard focus.
    focus: false
    enabled: !disabled
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: root.title.length > 0 ? root.title : root.tooltipText
    Accessible.description: root.subtitle
    Accessible.selected: root.selected
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: if (!root.disabled) root.clicked()

    property string icon
    // An application's own picture, shown instead of the glyph.
    property string iconSource: ""
    property string title
    property string subtitle
    property bool compact: false
    property string tooltipText: ""
    property bool selected: false
    property bool disabled: false
    signal clicked()

    implicitHeight: CortetsuDesign.rowHeight
    opacity: disabled ? 0.46 : 1
    property real visualScale: mouse.pressed ? CortetsuDesign.pressScale : 1
    // Keep the row's pointer bounds and layout stable. Only its painted
    // content contracts for press feedback, matching CortetsuButton.
    scale: 1

    Behavior on visualScale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusMedium
        active: root.selected
        disabled: root.disabled
        focused: root.activeFocus
        baseColor: root.selected
            ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.62)
            : "transparent"
        hoverColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.9)
        activeColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.72)
        outlineColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
            : root.selected
                ? Qt.alpha(CortetsuDesign.colorPrimary, 0.32)
                : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.14)
        outlined: root.selected
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        scale: root.visualScale
    }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 3
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selected
        width: 2
        height: 24
        radius: width / 2
        color: CortetsuDesign.colorWashi
        opacity: 0.88
        scale: root.visualScale
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? (root.width - 34) / 2 : CortetsuDesign.spacingStandard
        anchors.rightMargin: root.compact ? (root.width - 34) / 2 : CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingStandard
        scale: root.visualScale

        Item {
            visible: root.icon.length > 0
            width: visible ? 34 : 0
            height: 34
            anchors.verticalCenter: parent.verticalCenter

            CortetsuSurface {
                anchors.fill: parent
                radiusValue: CortetsuDesign.radiusSmall
                baseColor: root.selected
                    ? Qt.alpha(CortetsuDesign.colorPrimary, 0.16)
                    : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.68)
                outlined: false
            }

            CortetsuAppIcon {
                anchors.centerIn: parent
                size: CortetsuDesign.iconMediumPx
                source: root.iconSource
                glyph: root.icon
                fill: root.selected ? 1 : 0
                color: root.selected
                    ? CortetsuDesign.colorWashi
                    : CortetsuDesign.colorPrimary
            }
        }

        Column {
            visible: !root.compact
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit
            width: Math.max(0, parent.width - x)

            CortetsuText {
                width: parent.width
                text: root.title
                textSize: CortetsuDesign.bodyPx
                color: root.selected
                    ? CortetsuDesign.colorOnPrimaryContainer
                    : CortetsuDesign.colorOnSurface
                font.weight: root.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            CortetsuText {
                width: parent.width
                visible: text.length > 0
                text: root.subtitle
                textSize: CortetsuDesign.labelSmallPx
                color: root.selected
                    ? CortetsuDesign.colorOnPrimaryContainer
                    : CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    CortetsuTooltip {
        target: root
        hovered: mouse.containsMouse
        focused: root.activeFocus
        text: root.tooltipText
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.disabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.forceActiveFocus()
        onClicked: root.clicked()
    }

    Keys.onEnterPressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
}
