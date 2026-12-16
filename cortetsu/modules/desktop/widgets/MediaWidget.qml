pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// What is playing, with its transport.
RowLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: media
    readonly property MprisPlayer player: Players.active
    readonly property string art: player ? Players.getArtUrl(player) : ""
    spacing: widget.px(CortetsuDesign.spacingStandard)

    CortetsuRoundedImage {
        visible: media.art.length > 0
        Layout.preferredWidth: widget.height - widget.pad * 2
        Layout.preferredHeight: widget.height - widget.pad * 2
        source: media.art
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: widget.px(2)
        CortetsuText {
            Layout.fillWidth: true
            text: media.player ? (media.player.trackTitle || qsTr("Sin título")) : qsTr("Nada suena")
            textSize: widget.px(CortetsuTypography.bodyLargePx)
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        CortetsuText {
            Layout.fillWidth: true
            text: media.player ? (media.player.trackArtist || Players.getIdentity(media.player)) : qsTr("Reproduce algo en una aplicación de música o vídeo")
            textSize: widget.px(CortetsuTypography.bodySmallPx)
            color: CortetsuDesign.colorOnSurfaceVariant
            elide: Text.ElideRight
        }
        RowLayout {
            visible: !!media.player
            spacing: CortetsuDesign.spacingUnit
            CortetsuButton {
                compact: true; icon: "skip_previous"; label: ""
                tooltipText: qsTr("Anterior")
                disabled: widget.editing || !media.player?.canGoPrevious
                onClicked: media.player?.previous()
            }
            CortetsuButton {
                compact: true
                icon: media.player?.isPlaying ? "pause" : "play_arrow"
                label: ""
                tooltipText: media.player?.isPlaying ? qsTr("Pausar") : qsTr("Reproducir")
                disabled: widget.editing || !media.player?.canTogglePlaying
                onClicked: media.player?.togglePlaying()
            }
            CortetsuButton {
                compact: true; icon: "skip_next"; label: ""
                tooltipText: qsTr("Siguiente")
                disabled: widget.editing || !media.player?.canGoNext
                onClicked: media.player?.next()
            }
        }
    }
}
