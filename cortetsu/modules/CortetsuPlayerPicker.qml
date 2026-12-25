pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import "../components"
import "../services"
import "../theme"

// Who else could be playing, by name; the one in control is filled.
Flow {
    id: root

    visible: Players.list.length > 1
    spacing: CortetsuDesign.spacingCompact

    Repeater {
        model: root.visible ? Players.list : []

        CortetsuButton {
            id: chip
            required property MprisPlayer modelData
            compact: true
            active: chip.modelData === Players.active
            icon: ""
            label: Players.getIdentity(chip.modelData)
            tooltipText: qsTr("Controlar %1").arg(Players.getIdentity(chip.modelData))
            onClicked: Players.manualActive = chip.modelData
        }
    }
}
