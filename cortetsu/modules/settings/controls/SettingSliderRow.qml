pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// A value on a scale: the setting's card with a compact slider on its right.
// The figure has a reserved width so the row does not shift while it changes.
SettingRow {
    id: root

    property string valueText: ""
    property alias value: slider.value
    property alias from: slider.from
    property alias to: slider.to
    property alias step: slider.step
    // A level that can be silenced (an app's stream) carries its own mute
    // button, so silencing it never leaves the row with no way back.
    property bool mutable: false
    property bool muted: false
    signal moved(real value)
    signal muteToggled()

    dimmed: disabled && !mutable
    resetCurrent: slider.value
    onResetRequested: value => root.moved(value)

    CortetsuButton {
        objectName: "sliderMute"
        visible: root.mutable
        compact: true
        active: root.muted
        icon: root.muted ? "volume_off" : "volume_up"
        label: ""
        tooltipText: root.muted ? qsTr("Activar el sonido de %1").arg(root.title)
            : qsTr("Silenciar %1").arg(root.title)
        onClicked: root.muteToggled()
    }

    CortetsuSlider {
        id: slider
        objectName: "slider"
        accessibleName: root.title
        accessibleValue: root.valueText || Math.round(slider.progress * 100) + " %"
        Layout.preferredWidth: Math.round(Math.min(220, Math.max(96, root.width * 0.32)))
        disabled: root.disabled
        Accessible.name: root.title
        onMoved: next => root.moved(next)
    }

    CortetsuText {
        objectName: "sliderValue"
        Layout.minimumWidth: 48
        Layout.maximumWidth: Math.max(48, root.width * 0.3)
        visible: text.length > 0 && root.status !== "error"
        // Beside a slider that is off the row no longer dims this side.
        opacity: root.dimmed && slider.disabled ? 0.52 : 1
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        textSize: CortetsuTypography.labelMediumPx
        color: CortetsuDesign.colorOnSurfaceVariant
        // Some callers put a sentence of state here: it wraps and the card grows.
        wrapMode: Text.WordWrap
    }
}
