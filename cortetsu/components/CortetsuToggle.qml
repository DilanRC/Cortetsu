import QtQuick
import "../theme"
// design-lint: allow layout-small-target: the MouseArea below extends 5 px past each edge (56 × 36)
Item {
    id: root

    // Do not claim focus during component construction; click and Tab still
    // focus this control normally.
    focus: false
    enabled: !disabled
    activeFocusOnTab: true

    Accessible.role: Accessible.Switch
    Accessible.name: root.accessibleName
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: if (!root.disabled) root.toggled(!root.checked)
    Accessible.onToggleAction: if (!root.disabled) root.toggled(!root.checked)

    property string accessibleName: ""
    property bool checked: false
    property bool disabled: false
    signal toggled(bool checked)

    implicitWidth: 46
    implicitHeight: 26
    opacity: disabled ? 0.46 : 1
    scale: mouse.pressed ? CortetsuDesign.pressScale : 1

    Behavior on scale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusPill
        active: root.checked
        disabled: root.disabled
        // On is told apart from off by the track: indicator contrast (3:1).
        baseColor: root.checked
            ? CortetsuDesign.colorIndicator
            : Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.9)
        activeColor: CortetsuDesign.colorIndicator
        hoverColor: root.checked
            ? Qt.lighter(CortetsuDesign.colorIndicator, 1.08)
            : CortetsuDesign.colorSurfaceGlassStrong
        outlineColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
            : Qt.alpha(CortetsuDesign.colorOutline, 0.9)
        outlined: true
        focused: root.activeFocus
        hovered: mouse.containsMouse
        pressed: mouse.pressed
    }

    Rectangle {
        id: thumb
        objectName: "toggleThumb"
        // The knob stretches under the finger, towards where it will go.
        width: 18
        height: width
        radius: width / 2
        property real stretch: mouse.pressed ? 22 / 18 : 1
        transform: Scale {
            // Follows the knob's travel, so the flip on release does not jump.
            origin.x: thumb.width * (thumb.x - thumb.inset) / (root.width - thumb.width - 2 * thumb.inset)
            xScale: thumb.stretch
        }
        Behavior on stretch {
            NumberAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
        readonly property real inset: 4
        x: root.checked ? parent.width - width - inset : inset
        anchors.verticalCenter: parent.verticalCenter
        // The knob sits on the primary track when on: it takes the colour
        // made for that fill, which is not the light washi in every theme.
        color: root.checked
            ? CortetsuDesign.colorOnPrimary
            : CortetsuDesign.colorOnSurfaceMuted
        border.width: 1
        border.color: root.checked
            ? Qt.alpha(CortetsuDesign.colorSumi, 0.22)
            : Qt.alpha(CortetsuDesign.colorOutline, 0.5)

        Behavior on x {
            NumberAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }

    // The knob is drawn 46 × 26; the pointer target reaches 56 × 36 so a
    // standalone switch meets the shell's minimum target without moving
    // anything around it.
    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -5
        enabled: !root.disabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.forceActiveFocus()
        onClicked: root.toggled(!root.checked)
    }

    Keys.onEnterPressed: root.toggled(!root.checked)
    Keys.onReturnPressed: root.toggled(!root.checked)
    Keys.onSpacePressed: root.toggled(!root.checked)
}
