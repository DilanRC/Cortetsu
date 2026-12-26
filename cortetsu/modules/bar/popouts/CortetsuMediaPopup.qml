pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../desktop"
import "../../MediaTime.js" as MediaTime

// The player behind the Hub's media island: the cover, where the track is,
// its sound, the line being sung, and who else could be playing.
CortetsuPopupSurface {
    id: root

    required property var popouts
    readonly property MprisPlayer player: Players.active
    readonly property string art: Players.getArtUrl(player)
    readonly property real length: player?.lengthSupported ? player.length : 0

    implicitWidth: 372
    implicitHeight: body.implicitHeight + CortetsuDesign.spacingComfortable * 2

    onPlayerChanged: if (!player) popouts.releaseRequested("media")
    Component.onCompleted: if (!player) Qt.callLater(popouts.releaseRequested, "media")

    ServiceUse {
        target: Lyrics
        active: root.visible
    }
    Timer {
        running: root.visible && Players.playing && root.length > 0
        interval: 1000
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingStandard

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingComfortable

            Rectangle {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                radius: CortetsuDesign.radiusMedium
                color: CortetsuDesign.colorSurfaceHigh
                CortetsuIcon {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready
                    text: "music_note"
                    iconSize: CortetsuTypography.iconLargePx
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
                CortetsuRoundedImage {
                    id: cover
                    anchors.fill: parent
                    radius: parent.radius
                    source: root.art
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: CortetsuDesign.spacingUnit
                CortetsuText {
                    objectName: "mediaPopupTitle"
                    Layout.fillWidth: true
                    text: root.player?.trackTitle || qsTr("Pista sin título")
                    textSize: CortetsuTypography.bodyLargePx
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                CortetsuText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: [root.player?.trackArtist, root.player?.trackAlbum].filter(part => !!part).join(" · ")
                    textSize: CortetsuTypography.bodySmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }
                CortetsuText {
                    Layout.fillWidth: true
                    text: Players.getIdentity(root.player)
                    textSize: CortetsuTypography.labelSmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            CortetsuPinButton {
                objectName: "popoutPin"
                Layout.alignment: Qt.AlignTop
                pinned: root.popouts.pinned
                pinText: qsTr("Dejar abierta")
                unpinText: qsTr("Soltar")
                onClicked: root.popouts.pinRequested()
            }
        }

        CortetsuSpectrumView {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            form: CortetsuConfig.visualiserForm === "ring" ? "mirror" : CortetsuConfig.visualiserForm
            count: 36
            gap: 3
            active: root.visible && Players.playing
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: Lyrics.currentLine
            font.family: CortetsuDesign.fontInk
            font.italic: true
            textSize: CortetsuTypography.bodyPx
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.length > 0
            spacing: CortetsuDesign.spacingCompact
            CortetsuText {
                text: MediaTime.clock(root.player?.position ?? 0)
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                font.features: { "tnum": 1 }
            }
            CortetsuSlider {
                objectName: "mediaPopupSeek"
                Layout.fillWidth: true
                accessibleName: qsTr("Posición en la pista")
                accessibleValue: qsTr("%1 de %2").arg(MediaTime.clock(root.player?.position ?? 0)).arg(MediaTime.clock(root.length))
                from: 0
                to: Math.max(1, root.length)
                step: 5
                value: root.player?.position ?? 0
                disabled: !root.player?.canSeek
                onMoved: next => { if (root.player?.canSeek) root.player.position = next; }
            }
            CortetsuText {
                text: MediaTime.clock(root.length)
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                font.features: { "tnum": 1 }
            }
        }

        CortetsuMediaTransport {
            Layout.alignment: Qt.AlignHCenter
            player: root.player
            emphasised: true
        }

        CortetsuPlayerPicker {
            Layout.fillWidth: true
        }
    }
}
