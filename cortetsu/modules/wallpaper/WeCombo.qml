import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Drop-down of the properties: a 34 px field and, when open, its list in the
// flow under it (a panel that scrolls cannot hold a floating list). `model`
// is [{ key, label }].
Column {
    id: root

    property var model: []
    property string current
    property bool open: false
    property string accessibleName
    signal activated(string key)

    readonly property var currentOption: root.model.find(option => String(option.key) === root.current)

    width: parent ? parent.width : 170
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && root.open
    Keys.onEscapePressed: root.open = false

    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
    Rectangle {
        width: root.width
        height: 34
        color: fieldMouse.containsMouse ? We.controlHover : We.control
        border.width: root.open || root.activeFocus ? 1 : 0
        border.color: We.accent
        activeFocusOnTab: true
        Accessible.role: Accessible.ComboBox
        Accessible.name: root.accessibleName
        CortetsuText {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: caret.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentOption?.label ?? root.current
            textSize: We.fontNormal
            color: We.text
            elide: Text.ElideRight
        }
        WeIcon {
            id: caret
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: "arrow_drop_down"
            fillAxis: 0
            iconSize: 22
            color: We.text
        }
        MouseArea { id: fieldMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { parent.forceActiveFocus(); root.open = !root.open; } }
        Keys.onReturnPressed: root.open = !root.open
        Keys.onSpacePressed: root.open = !root.open
    }
    Column {
        visible: root.open
        width: root.width
        Rectangle { width: parent.width; height: 1; color: We.accent }
        Repeater {
            model: root.model
            // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
            delegate: Rectangle {
                id: option
                required property var modelData
                width: root.width
                height: 28
                color: String(option.modelData.key) === root.current ? We.accent : optionMouse.containsMouse ? We.control : We.popupBg
                CortetsuText { anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: option.modelData.label; textSize: We.fontNormal; color: String(option.modelData.key) === root.current ? We.onFill : We.text }
                MouseArea { id: optionMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.activated(String(option.modelData.key)); root.open = false; } }
            }
        }
    }
}
