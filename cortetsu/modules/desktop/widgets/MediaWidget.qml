pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// What is playing, with its transport.
CortetsuMediaCard {
    id: media
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    player: Players.active
    readonly property string art: player ? Players.getArtUrl(player) : ""

    spacing: widget.px(CortetsuDesign.spacingStandard)
    lineSpacing: widget.px(2)
    coverVisible: art.length > 0
    coverSize: widget.height - widget.pad * 2 - widget.headerHeight
    cover: CortetsuRoundedImage { source: media.art; radius: CortetsuDesign.radiusSmall }
    title: player ? (player.trackTitle || qsTr("Sin título")) : qsTr("Nada suena")
    subtitle: player ? (player.trackArtist || Players.getIdentity(player)) : qsTr("Reproduce algo en una aplicación de música o vídeo")
    titleSize: widget.px(CortetsuTypography.bodyLargePx)
    subtitleSize: widget.px(CortetsuTypography.bodySmallPx)
    controlsBelow: true
    controls: CortetsuMediaTransport {
        player: media.player
        locked: media.widget.editing
        spacing: CortetsuDesign.spacingUnit
    }
}
