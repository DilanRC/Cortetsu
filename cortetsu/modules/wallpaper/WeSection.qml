import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Collapsible sidebar section: a triangle, the title and its content.
Column {
    id: root

    property string title
    property bool expanded: false
    // Orange note after the title: «(Filtrado)».
    property string note
    default property alias content: body.data

    spacing: 6
    width: parent ? parent.width : implicitWidth

    Item {
        width: root.width
        height: headerText.implicitHeight + 6
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.title
        Accessible.description: root.expanded ? qsTr("Expandido") : qsTr("Plegado")
        CortetsuIcon {
            id: triangle
            x: 4
            y: 0
            height: headerText.implicitHeight
            text: root.expanded ? "arrow_drop_down" : "arrow_right"
            iconSize: CortetsuTypography.iconMediumPx
            color: We.text
        }
        CortetsuText {
            id: headerText
            x: 28
            width: Math.min(implicitWidth, parent.width - 28 - (noteText.visible ? noteText.implicitWidth + 6 : 0))
            text: root.title
            textSize: We.fontNormal + 2
            color: We.text
            elide: Text.ElideRight
        }
        CortetsuText {
            id: noteText
            visible: root.note.length > 0
            x: headerText.x + headerText.width + 6
            text: root.note
            textSize: We.fontNormal + 2
            color: We.filtered
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
        Keys.onReturnPressed: root.expanded = !root.expanded
        Keys.onSpacePressed: root.expanded = !root.expanded
    }
    Column {
        id: body
        visible: root.expanded
        x: 4
        width: root.width - 4
        spacing: 6
    }
}
