import QtQuick

// Play or pause for an MPRIS player (or null).
CortetsuButton {
    id: root

    required property var player
    property bool locked: false

    objectName: "mediaPlay"
    compact: true
    icon: root.player?.isPlaying ? "pause" : "play_arrow"
    label: ""
    tooltipText: root.player?.isPlaying ? qsTr("Pausar") : qsTr("Reproducir")
    disabled: root.locked || !root.player?.canTogglePlaying
    onClicked: root.player?.togglePlaying()
}
