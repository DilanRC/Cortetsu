import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Collapsible group: the title at 130 % with an accent triangle that turns
// -90 degrees when closed, and the content indented 10 px behind a 1 px
// accent line.
Column {
    id: root

    property string title
    property string detail
    property bool expanded: true
    default property alias content: body.data

    width: parent ? parent.width : implicitWidth
    spacing: 2

    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
    Item {
        width: root.width
        height: 32
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.title
        Accessible.description: root.expanded ? qsTr("Expandido") : qsTr("Plegado")
        WeIcon {
            id: triangle
            anchors.verticalCenter: parent.verticalCenter
            text: "arrow_drop_down"
            fillAxis: 0
            iconSize: 24
            color: We.accent
            rotation: root.expanded ? 0 : -90
        }
        CortetsuText {
            anchors.left: triangle.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            textSize: We.fontNormal + 4
            color: We.text
        }
        CortetsuText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.detail.length > 0
            text: root.detail
            textSize: We.fontSmall
            color: We.textSecondary
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.expanded = !root.expanded }
        Keys.onReturnPressed: root.expanded = !root.expanded
        Keys.onSpacePressed: root.expanded = !root.expanded
    }
    Item {
        visible: root.expanded
        width: root.width
        height: body.implicitHeight
        Rectangle { x: 0; width: 1; height: parent.height; color: We.accent }
        Column {
            id: body
            x: 11
            width: parent.width - 11
            spacing: 2
        }
    }
}
