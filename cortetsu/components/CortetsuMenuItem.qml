import QtQuick
import QtQuick.Controls
import "../theme"

// One row of CortetsuContextMenu: an optional Material Symbol, the label and,
// for a destructive action (`danger`), the vermillion tone. Disabled rows stay
// visible at low contrast so the menu keeps its shape.
MenuItem {
    id: root

    property string iconName: ""
    property bool danger: false

    implicitHeight: CortetsuDesign.controlHeight
    // The pointer marks the row it is over, as the keys do.
    hoverEnabled: true
    readonly property bool lit: enabled && (hovered || highlighted)
    leftPadding: CortetsuDesign.spacingStandard
    rightPadding: CortetsuDesign.spacingStandard
    readonly property color tone: !enabled ? CortetsuDesign.colorOutline
        : danger ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurface

    contentItem: Row {
        spacing: CortetsuDesign.spacingStandard
        CortetsuIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.iconName
            iconSize: 18
            color: root.danger && root.enabled ? root.tone
                : root.enabled ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOutline
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            width: root.availableWidth - (root.iconName !== "" ? 18 + parent.spacing : 0)
            text: root.text
            color: root.tone
            elide: Text.ElideRight
        }
    }

    background: Rectangle {
        implicitWidth: 240
        radius: CortetsuDesign.radiusMedium
        color: !root.enabled ? "transparent"
            : root.down ? Qt.alpha(root.danger ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary, 0.22)
            : root.lit ? Qt.alpha(root.danger ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurface, 0.1)
            : "transparent"
        Behavior on color { ColorAnimation { duration: CortetsuDesign.motionFastMs } }
    }
}
