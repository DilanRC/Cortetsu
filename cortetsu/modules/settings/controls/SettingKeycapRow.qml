pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// A binding to read: what it does, and its chord as one keycap per key.
SettingRow {
    id: root

    property string chord: ""
    readonly property var keys: root.chord.split(/\s+\+\s+/).filter(key => key.length > 0)

    Flow {
        objectName: "keycaps"
        Layout.maximumWidth: Math.max(120, root.width * 0.55)
        Layout.preferredWidth: Math.min(oneLine, Math.max(120, root.width * 0.55))
        readonly property real oneLine: {
            let total = 0;
            for (let i = 0; i < children.length; ++i)
                if (children[i].keycap === true)
                    total += children[i].width + (total > 0 ? spacing : 0);
            return Math.ceil(total);
        }
        spacing: CortetsuDesign.spacingUnit
        Accessible.role: Accessible.StaticText
        Accessible.name: root.chord

        Repeater {
            model: root.keys

            Rectangle {
                id: cap
                required property string modelData
                readonly property bool keycap: true
                width: Math.max(26, label.implicitWidth + 14)
                height: 24
                radius: CortetsuDesign.radiusSmall
                color: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.9)
                border.width: 1
                border.color: CortetsuDesign.colorOutlineVariant

                CortetsuText {
                    id: label
                    anchors.centerIn: parent
                    text: cap.modelData
                    textSize: CortetsuTypography.labelSmallPx
                    font.family: CortetsuTokens.font.mono.medium.family
                    Accessible.ignored: true
                }
            }
        }
    }
}
