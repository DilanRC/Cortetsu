import QtQuick
import "../../../components"

// One row of the package table: name, installed, new, size.
Row {
    id: cells
    required property var texts
    property bool header: false
    readonly property var columns: [0.40, 0.22, 0.22, 0.16]
    Repeater {
        model: cells.texts
        delegate: CortetsuText {
            required property string modelData
            required property int index
            width: cells.width * cells.columns[index]
            text: modelData
            elide: Text.ElideRight
            horizontalAlignment: index === 3 ? Text.AlignRight : Text.AlignLeft
            opacity: cells.header ? 0.7 : 1
            font.weight: cells.header ? Font.DemiBold : Font.Normal
        }
    }
}
