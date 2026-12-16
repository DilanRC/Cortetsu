import QtQuick.Layouts
import "../../../theme"

// Groups of a page: `content` first, then `aside`. One column, unless the page
// is a dashboard or a master-detail (`split`) and there are 1008 px for two.
GridLayout {
    id: root

    default property alias content: leadColumn.data
    property alias aside: followColumn.data
    property bool split: false
    readonly property bool twoColumns: root.split && root.width >= 1008 && followColumn.visible

    Layout.fillWidth: true
    columns: root.twoColumns ? 2 : 1
    columnSpacing: CortetsuDesign.spacingSpacious
    rowSpacing: CortetsuDesign.spacingSpacious
    uniformCellWidths: root.twoColumns

    ColumnLayout {
        id: leadColumn
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.alignment: Qt.AlignTop
        spacing: CortetsuDesign.spacingSpacious
    }

    ColumnLayout {
        id: followColumn
        visible: children.length > 0
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.alignment: Qt.AlignTop
        spacing: CortetsuDesign.spacingSpacious
    }
}
