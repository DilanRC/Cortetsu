import QtQuick
import QtQuick.Controls
import "../theme"

// A right-click menu in the shell's material: a rounded glass card with a
// soft edge, rows from CortetsuMenuItem, and a short fade + scale from the
// pointer. popupAt() keeps the whole card inside its parent, so a click near
// the right or bottom edge opens it toward the inside instead of clipping it.
Menu {
    id: root

    property string heading: ""
    property string subheading: ""

    implicitWidth: 264
    popupType: Popup.Item
    padding: CortetsuDesign.spacingCompact
    margins: CortetsuDesign.spacingCompact
    topPadding: heading !== "" ? headerItem.height + CortetsuDesign.spacingCompact : CortetsuDesign.spacingCompact

    function popupAt(x: real, y: real): void {
        const host = parent;
        const w = implicitWidth;
        const h = implicitHeight;
        const left = host && x + w > host.width ? Math.max(0, x - w) : x;
        const top = host && y + h > host.height ? Math.max(0, y - h) : y;
        popup(left, top);
    }

    delegate: CortetsuMenuItem {}

    background: Rectangle {
        implicitWidth: root.implicitWidth
        color: CortetsuDesign.colorSurfaceHigh
        radius: CortetsuDesign.radiusLarge
        border.width: 1
        border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.8)

        Column {
            id: headerItem
            visible: root.heading !== ""
            x: CortetsuDesign.spacingStandard + CortetsuDesign.spacingCompact
            y: CortetsuDesign.spacingStandard
            width: parent.width - x * 2
            bottomPadding: CortetsuDesign.spacingCompact
            spacing: CortetsuDesign.spacingUnit
            CortetsuText {
                width: parent.width
                text: root.heading
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            CortetsuText {
                width: parent.width
                visible: text !== ""
                text: root.subheading
                textSize: 11
                color: CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: CortetsuDesign.motionFastMs }
        NumberAnimation {
            property: "scale"; from: 0.96; to: 1; duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut
        }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: CortetsuDesign.motionFastMs }
    }
}
