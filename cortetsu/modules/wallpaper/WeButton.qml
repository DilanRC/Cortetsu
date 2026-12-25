import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Flat rectangular button of the Wallpaper Engine copy (see WeTheme.js).
// `tone`: "accent" (primary), "secondary" (#193349) or "flat" (text only).
Item {
    id: root

    property string label
    property string icon
    property string tone: "secondary"
    property bool disabled: false
    // Active tab: filled with the accent like a primary button.
    property bool active: false
    property bool outlined: false
    property int textSize: We.fontNormal
    property string tooltipText: ""
    // Orange note after the label: «(Filtrado)».
    property string suffix: ""
    signal clicked()

    // One that cannot be pressed does not call with the accent.
    readonly property bool filled: !root.disabled && (root.active || root.tone === "accent" || root.tone === "danger")
    property color ink: root.disabled ? We.textDisabled : root.filled ? We.onFill : We.text

    implicitWidth: row.implicitWidth + 24
    implicitHeight: We.controlHeight
    activeFocusOnTab: true
    opacity: root.disabled ? 0.7 : 1

    Accessible.role: Accessible.Button
    Accessible.name: root.label.length > 0 ? root.label : root.tooltipText
    Accessible.focusable: !root.disabled
    Accessible.onPressAction: if (!root.disabled) root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: We.radius
        color: root.tone === "flat" && !root.active ? "transparent"
            : root.tone === "danger" ? (mouse.containsMouse && !root.disabled ? We.dangerFillHover : We.dangerFill)
            : root.filled ? (mouse.containsMouse && !root.disabled ? We.accentHover : We.accent)
            : (mouse.containsMouse && !root.disabled ? We.controlHover : We.control)
        border.width: root.activeFocus ? 2 : root.outlined ? 1 : 0
        border.color: root.activeFocus ? We.text : We.controlBorder
    }

    Row {
        id: row
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.tone === "flat" && root.label.length > 0 && root.icon.length === 0 ? -(root.width - row.implicitWidth) / 2 : 0
        spacing: 6
        CortetsuIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            iconSize: CortetsuTypography.iconSmallPx
            color: root.ink
        }
        CortetsuText {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            textSize: root.textSize
            color: root.ink
        }
        CortetsuText {
            visible: root.suffix.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.suffix
            textSize: root.textSize
            color: We.filtered
        }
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

    CortetsuTooltip {
        target: root
        hovered: mouse.containsMouse
        focused: root.activeFocus
        text: root.tooltipText
    }

    Keys.onEnterPressed: if (!root.disabled) root.clicked()
    Keys.onReturnPressed: if (!root.disabled) root.clicked()
    Keys.onSpacePressed: if (!root.disabled) root.clicked()
}
