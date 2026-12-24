import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// CortetsuStateMessage in Orbital's fixed dark palette: the theme's own ink is
// dark in Washi and would not be read here. Same properties and same action.
Item {
    id: root

    property string kind: "empty"
    property string icon: kind === "loading" ? "sync" : kind === "error" ? "error_outline" : "inbox"
    property string title
    property string detail
    property string actionLabel
    property string actionIcon
    readonly property bool actionable: actionLabel.length > 0 && kind !== "loading"
    signal activated()

    implicitWidth: 280
    implicitHeight: column.implicitHeight

    Column {
        id: column
        width: root.width
        spacing: 8

        CortetsuIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            iconSize: CortetsuTypography.iconLargePx
            color: root.kind === "error" ? We.danger : We.textSecondary
            RotationAnimation on rotation {
                running: root.kind === "loading" && root.visible && !CortetsuDesign.reducedMotion
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: CortetsuDesign.motionPanelMs * 2
            }
        }
        CortetsuText {
            width: column.width
            text: root.title
            textSize: We.fontMedium
            color: We.text
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
        CortetsuText {
            width: column.width
            visible: text.length > 0
            text: root.detail
            textSize: We.fontNormal
            color: We.textSecondary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
        WeButton {
            objectName: "stateAction"
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, column.width)
            visible: root.actionable
            label: root.actionLabel
            icon: root.actionIcon
            onClicked: root.activated()
        }
    }
}
