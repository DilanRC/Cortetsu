import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// The title of a group inside a section, with how many there are.
CortetsuText {
    id: root
    property string label: ""
    property int count: -1
    text: root.count >= 0 ? `${root.label} · ${root.count}` : root.label
    Accessible.role: Accessible.Heading
    textSize: CortetsuTypography.titleSmallPx
    font.weight: Font.DemiBold
    elide: Text.ElideRight
}
