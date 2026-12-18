import QtQuick
import "../../components"
import "WeTheme.js" as We

// «Propiedades ———»: the title and an accent line that takes the rest.
Item {
    id: root
    property string title
    property string detail
    width: parent ? parent.width : implicitWidth
    height: 30
    CortetsuText {
        id: heading
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        textSize: We.fontNormal + 1
        color: We.text
    }
    CortetsuText {
        id: note
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.detail.length > 0
        text: root.detail
        textSize: We.fontSmall
        color: We.filtered
    }
    Rectangle {
        anchors.left: heading.right
        anchors.leftMargin: 5
        anchors.right: note.visible ? note.left : parent.right
        anchors.rightMargin: note.visible ? 8 : 0
        anchors.verticalCenter: parent.verticalCenter
        height: 1
        color: We.rowDivider
    }
}
