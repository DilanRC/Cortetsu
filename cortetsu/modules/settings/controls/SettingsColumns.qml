import QtQuick.Layouts
import "../../../theme"

// Groups of a page in one column: `content` first, then `aside`. The two
// lists let a page say which groups lead and which follow them.
ColumnLayout {
    id: root

    default property alias content: leadColumn.data
    property alias aside: followColumn.data

    Layout.fillWidth: true
    spacing: CortetsuDesign.spacingSpacious

    ColumnLayout {
        id: leadColumn
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingSpacious
    }

    ColumnLayout {
        id: followColumn
        visible: children.length > 0
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingSpacious
    }
}
