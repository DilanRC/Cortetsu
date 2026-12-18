import QtQuick
import "../../components"
import "WeTheme.js" as We

// Slider of the properties panel: a 3 px bar, an accent filled part, a round
// 14 px knob and the number at the right. `moved(value)` fires while dragging
// and with Left/Right.
Item {
    id: root

    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    property bool disabled: false
    property string accessibleName
    property string valueText: ""
    signal moved(real value)

    readonly property real fraction: root.to > root.from ? Math.max(0, Math.min(1, (root.value - root.from) / (root.to - root.from))) : 0
    readonly property real trackWidth: track.width

    implicitWidth: 170
    implicitHeight: 36
    activeFocusOnTab: !root.disabled
    opacity: root.disabled ? 0.5 : 1
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName

    function setFromX(x: real): void {
        const raw = root.from + Math.max(0, Math.min(1, x / track.width)) * (root.to - root.from);
        const snapped = root.step > 0 ? Math.round(raw / root.step) * root.step : raw;
        root.moved(Math.max(root.from, Math.min(root.to, snapped)));
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: label.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        height: 3
        // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
        radius: 2
        color: We.control
        Rectangle { width: parent.width * root.fraction; height: parent.height; radius: 2; color: We.accent }
        Rectangle {
            x: parent.width * root.fraction - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
            radius: 7
            color: We.accent
            border.width: root.activeFocus ? 2 : 0
            border.color: We.text
            // design-lint: allow motion-scale-from-zero: a 10 % press dip like Wallpaper Engine's slider handle, not an entrance from zero
            scale: drag.pressed ? 0.9 : 1
        }
    }
    CortetsuText {
        id: label
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        horizontalAlignment: Text.AlignRight
        text: root.valueText || String(Math.round(root.value * 100) / 100)
        textSize: We.fontNormal
        color: We.text
    }
    MouseArea {
        id: drag
        x: track.x - 7
        width: track.width + 14
        height: parent.height
        enabled: !root.disabled
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => { root.forceActiveFocus(); root.setFromX(mouse.x - 7); }
        onPositionChanged: mouse => { if (pressed) root.setFromX(mouse.x - 7); }
    }
    Keys.onLeftPressed: root.moved(Math.max(root.from, root.value - Math.max(root.step, 1e-9)))
    Keys.onRightPressed: root.moved(Math.min(root.to, root.value + Math.max(root.step, 1e-9)))
}
