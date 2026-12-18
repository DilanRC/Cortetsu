import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Square checkbox with its label, as in the filter sidebar. `glyph` puts a
// coloured icon (heart, trophy) between the box and the text.
// design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
Item {
    id: root

    property string label
    property bool checked: false
    property string glyph
    property color glyphColor: We.text
    property bool disabled: false
    signal toggled()

    implicitWidth: row.implicitWidth
    implicitHeight: 21
    activeFocusOnTab: true
    opacity: root.disabled ? 0.6 : 1

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.checked: root.checked
    Accessible.focusable: !root.disabled
    Accessible.onToggleAction: if (!root.disabled) root.toggled()

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Rectangle {
            width: 15
            height: 15
            anchors.verticalCenter: parent.verticalCenter
            // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
            radius: 1
            color: root.checked ? We.accent : "transparent"
            border.width: root.activeFocus ? 2 : 1
            border.color: root.activeFocus ? We.text : We.accent
            CortetsuIcon {
                anchors.centerIn: parent
                visible: root.checked
                text: "check"
                iconSize: 13
                color: We.bg
            }
        }
        WeIcon {
            visible: root.glyph.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            iconSize: CortetsuTypography.iconSmallPx
            color: root.glyphColor
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            textSize: We.fontNormal
            color: We.text
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.disabled
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.toggled(); }
    }
    Keys.onSpacePressed: if (!root.disabled) root.toggled()
    Keys.onReturnPressed: if (!root.disabled) root.toggled()
}
