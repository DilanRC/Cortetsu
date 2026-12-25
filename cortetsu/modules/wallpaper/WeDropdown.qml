import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Flat drop-down of the Wallpaper Engine copy: a field with a caret and a
// plain #193349 list under it. `model` is [{ key, label }]; the owner keeps
// `open` (so Escape can close it before the whole manager) and `current`.
// The list is a child of this item: no ancestor may clip it.
Item {
    id: root

    property var model: []
    property string current
    property string title      // fixed text instead of the current label
    property bool open: false
    property int textSize: We.fontNormal
    property real radius: We.radius
    property bool large: false // «Tu contenido»: a bigger field
    signal activated(string key)
    signal toggled()

    readonly property int index: Math.max(0, root.model.findIndex(option => option.key === root.current))

    implicitWidth: 220
    implicitHeight: root.large ? 36 : We.controlHeight
    activeFocusOnTab: true
    z: root.open ? 10 : 0

    Accessible.role: Accessible.ComboBox
    Accessible.name: root.title || root.model[root.index]?.label || ""
    Accessible.focusable: true

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.large ? (mouse.containsMouse ? We.controlHover : "transparent") : mouse.containsMouse ? We.controlHover : We.control
        border.width: root.activeFocus ? 2 : 0
        border.color: We.text
    }
    CortetsuText {
        anchors.left: parent.left
        anchors.leftMargin: root.large ? 8 : 20
        anchors.right: caret.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.title || root.model[root.index]?.label || ""
        textSize: root.large ? We.fontLarge : root.textSize
        color: We.text
        elide: Text.ElideRight
    }
    CortetsuIcon {
        id: caret
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: "arrow_drop_down"
        iconSize: CortetsuTypography.iconMediumPx
        color: We.text
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.toggled(); }
    }

    Rectangle {
        visible: root.open
        x: 0; y: root.height - 1
        width: list.width; height: list.height + 2
        color: We.popupBg
        border.width: 1
        border.color: We.accent
    }
    Column {
        id: list
        objectName: "weDropdownList"
        visible: root.open
        y: root.height
        width: Math.max(root.width, 200)
        Repeater {
            model: root.model
            // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
            delegate: Rectangle {
                id: option
                required property var modelData
                required property int index
                width: list.width
                height: 26
                color: optionMouse.containsMouse ? We.control : option.modelData.key === root.current ? We.accent : We.popupBg
                CortetsuText {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: option.modelData.label
                    textSize: root.textSize
                    color: !optionMouse.containsMouse && option.modelData.key === root.current ? We.onFill : We.text
                    font.weight: option.modelData.key === root.current ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    id: optionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.activated(option.modelData.key); root.toggled(); }
                }
            }
        }
    }

    Keys.onDownPressed: event => {
        if (root.open && root.model.length) root.activated(root.model[Math.min(root.model.length - 1, root.index + 1)].key);
        else root.toggled();
        event.accepted = true;
    }
    Keys.onUpPressed: event => {
        if (root.open && root.model.length) root.activated(root.model[Math.max(0, root.index - 1)].key);
        event.accepted = root.open;
    }
    Keys.onReturnPressed: root.toggled()
    Keys.onSpacePressed: root.toggled()
}
