import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

// The width comes from the caller (a Layout, an anchor or an explicit value)
// and only the height follows the content. Deriving the width from the
// content as well made a Layout and this item resize each other forever.
//
// Nothing found and nothing working are not the end of the road: `actionLabel`
// says the next step and `activated` takes it. The design lint asks for one,
// or for the reason why there is none (state-dead-end).
Item {
    id: root

    property string kind: "empty"
    property string icon: kind === "loading" ? "sync" : kind === "error" ? "error_outline" : "inbox"
    property string title
    property string detail
    property string actionLabel
    property string actionIcon
    property bool actionDisabled: false
    // While it loads there is nothing to decide yet.
    readonly property bool actionable: actionLabel.length > 0 && kind !== "loading"
    signal activated()

    implicitWidth: 280
    implicitHeight: column.implicitHeight

    Column {
        id: column
        width: root.width
        spacing: CortetsuDesign.spacingCompact

        CortetsuIcon {
            id: stateIcon
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            iconSize: CortetsuTypography.iconLargePx
            color: root.kind === "error" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant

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
            textSize: CortetsuTypography.bodyPx
            color: CortetsuDesign.colorOnSurface
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        CortetsuText {
            width: column.width
            visible: text.length > 0
            text: root.detail
            textSize: CortetsuTypography.bodySmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        CortetsuButton {
            objectName: "stateAction"
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, column.width)
            visible: root.actionable
            label: root.actionLabel
            icon: root.actionIcon
            disabled: root.actionDisabled
            onClicked: root.activated()
        }
    }
}
