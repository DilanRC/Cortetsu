import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// One column of a property strip: the label stepped back over its value, in
// tabular figures.
ColumnLayout {
    id: root

    property string label: ""
    property string value: ""
    property bool attention: false

    Layout.fillWidth: true
    Layout.alignment: Qt.AlignTop
    spacing: 1
    Accessible.role: Accessible.StaticText
    Accessible.name: `${root.label}: ${root.value}`

    CortetsuText {
        Layout.fillWidth: true
        text: root.label
        textSize: CortetsuTypography.labelSmallPx
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
        Accessible.ignored: true
    }

    CortetsuText {
        objectName: "value"
        Layout.fillWidth: true
        text: root.value
        textSize: CortetsuTypography.bodyLargePx
        font.family: CortetsuTokens.font.mono.medium.family
        font.features: ({ "tnum": 1 })
        font.weight: Font.DemiBold
        color: root.attention ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurface
        wrapMode: Text.Wrap
        Accessible.ignored: true
    }
}
