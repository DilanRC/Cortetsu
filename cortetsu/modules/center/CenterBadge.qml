import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// A state in one or two words. The tone repeats what the word says.
Rectangle {
    id: root
    property string text: ""
    property color tone: CortetsuDesign.colorOnSurfaceVariant

    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 6
    radius: height / 2
    color: Qt.alpha(CortetsuDesign.colorOnSurface, 0.06)
    border.width: CortetsuDesign.outlineWidth
    border.color: root.tone

    CortetsuText {
        id: label
        anchors.centerIn: parent
        text: root.text
        textSize: CortetsuTypography.labelSmallPx
        color: CortetsuDesign.colorOnSurface
    }
}
