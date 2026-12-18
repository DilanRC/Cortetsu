import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// One row of the properties panel: a grey icon (the author's rows have none),
// the label and, to the right, the control column (the default content).
Item {
    id: root

    property string icon
    property string label
    property int controlWidth: 170
    default property alias control: controlColumn.data

    width: parent ? parent.width : implicitWidth
    implicitHeight: Math.max(36, controlColumn.implicitHeight + 4)

    WeIcon {
        id: glyph
        visible: root.icon.length > 0
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        fillAxis: 0
        text: root.icon
        iconSize: 16
        color: We.textSecondary
    }
    CortetsuText {
        anchors.left: parent.left
        anchors.leftMargin: root.icon.length > 0 ? 24 : 0
        anchors.right: controlColumn.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        textSize: We.fontNormal + 1
        color: We.text
        elide: Text.ElideRight
    }
    Column {
        id: controlColumn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: root.controlWidth
    }
}
