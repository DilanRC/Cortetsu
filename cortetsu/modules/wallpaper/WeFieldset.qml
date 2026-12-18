import QtQuick
import "../../components"
import "WeTheme.js" as We

// «Mostrar solo:» box: a 1 px frame with its title cut into the top edge.
Item {
    id: root

    property string title
    default property alias content: body.data

    width: parent ? parent.width : implicitWidth
    implicitHeight: body.implicitHeight + 28

    Rectangle {
        x: 0
        y: 10
        width: root.width
        height: root.height - 10
        color: "transparent"
        border.width: 1
        border.color: We.fieldset
    }
    CortetsuText {
        x: 6
        text: root.title
        textSize: We.fontNormal + 1
        color: We.text
        leftPadding: 4
        rightPadding: 4
    }
    Column {
        id: body
        x: 12
        y: 24
        width: root.width - 24
        spacing: 6
    }
}
