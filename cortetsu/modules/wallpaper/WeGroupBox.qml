import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// `fieldset.groupBox` of the settings: a 1 px frame with an icon and a title
// cut into its top edge, padding 10/10/5.
Item {
    id: root

    property string title
    property string icon
    default property alias content: body.data

    width: parent ? parent.width : implicitWidth
    implicitHeight: body.implicitHeight + 34

    Rectangle {
        y: 10
        width: root.width
        height: root.height - 10
        color: "transparent"
        border.width: 1
        border.color: We.fieldset
    }
    Rectangle {
        x: 6
        width: heading.implicitWidth + 8
        height: heading.implicitHeight
        color: We.bg
        Row {
            id: heading
            x: 4
            spacing: 5
            CortetsuIcon { visible: root.icon.length > 0; anchors.verticalCenter: parent.verticalCenter; text: root.icon; iconSize: CortetsuTypography.iconSmallPx; color: We.text }
            CortetsuText { text: root.title; textSize: We.fontNormal + 2; color: We.text }
        }
    }
    Column {
        id: body
        x: 10
        y: 28
        width: root.width - 20
        spacing: 2
    }
}
