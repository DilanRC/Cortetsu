pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// The cover inside a ring of sound; a click plays or pauses. It stands on the
// wallpaper without a card, like the clock.
Item {
    id: sound
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    readonly property var player: Players.active
    readonly property string art: player ? Players.getArtUrl(player) : ""
    readonly property real side: Math.min(width, height - plate.height - sound.widget.px(CortetsuDesign.spacingCompact))

    CortetsuSpectrumView {
        id: ring
        objectName: "soundWidgetRing"
        anchors.horizontalCenter: parent.horizontalCenter
        width: sound.side
        height: sound.side
        form: "ring"
        count: 48
        gap: sound.widget.px(3)
        hole: 0.6
        active: sound.widget.live && Players.playing
    }

    Rectangle {
        anchors.centerIn: ring
        width: Math.round(sound.side * 0.54)
        height: width
        radius: width / 2
        color: CortetsuDesign.colorSurfaceGlassStrong
        CortetsuIcon {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: "music_note"
            iconSize: sound.widget.px(CortetsuTypography.iconLargePx)
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        CortetsuRoundedImage {
            id: cover
            anchors.fill: parent
            radius: parent.radius
            source: sound.art
        }
        CortetsuMediaPlayButton {
            anchors.centerIn: parent
            visible: hover.hovered || !Players.playing || activeFocus
            player: sound.player
            locked: sound.widget.editing
            active: true
        }
        HoverHandler { id: hover }
    }

    // The wallpaper can be any colour: the words bring their own ground.
    Rectangle {
        id: plate
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, title.implicitWidth + sound.widget.px(CortetsuDesign.spacingStandard) * 2)
        height: title.implicitHeight + sound.widget.px(CortetsuDesign.spacingUnit) * 2
        radius: height / 2
        color: CortetsuDesign.colorSurfaceGlassStrong
    }
    CortetsuText {
        id: title
        anchors.centerIn: plate
        width: plate.width - sound.widget.px(CortetsuDesign.spacingStandard) * 2
        horizontalAlignment: Text.AlignHCenter
        text: sound.player ? [sound.player.trackTitle || qsTr("Sin título"), sound.player.trackArtist].filter(part => !!part).join(" · ") : qsTr("Nada suena")
        textSize: sound.widget.px(CortetsuTypography.bodyPx)
        elide: Text.ElideRight
    }
}
