import QtQuick
import QtQuick.Layouts
import "../theme"

// Previous, play or pause, next, for an MPRIS player (or null). `locked`
// takes every button out of use, as in the desktop widget editor.
RowLayout {
    id: root

    required property var player
    property bool locked: false
    // The play button is filled, where it is the main action of the view.
    property bool emphasised: false

    spacing: CortetsuDesign.spacingCompact

    CortetsuButton {
        objectName: "mediaPrevious"
        compact: true; icon: "skip_previous"; label: ""
        tooltipText: qsTr("Pista anterior")
        disabled: root.locked || !root.player?.canGoPrevious
        onClicked: root.player?.previous()
    }
    CortetsuMediaPlayButton {
        player: root.player
        locked: root.locked
        active: root.emphasised
    }
    CortetsuButton {
        objectName: "mediaNext"
        compact: true; icon: "skip_next"; label: ""
        tooltipText: qsTr("Pista siguiente")
        disabled: root.locked || !root.player?.canGoNext
        onClicked: root.player?.next()
    }
}
