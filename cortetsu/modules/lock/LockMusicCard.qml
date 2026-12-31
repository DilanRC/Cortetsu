pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../MediaTime.js" as MediaTime
import "../WindowPrivacy.js" as WindowPrivacy
import ".."

// What plays, as a tall card at the clock's side (Nebula's music wing): the
// cover large, title, artist and the controls the player supports. A
// control hands the keyboard back to the password at once.
Item {
    id: root

    readonly property var player: Players.active
    // A player marked in «Ventanas privadas» plays on, unnamed.
    readonly property bool concealed: WindowPrivacy.isPrivate(root.player?.desktopEntry, CortetsuConfig.privateApps)
    signal handBackFocus()

    implicitWidth: CortetsuDesign.spacingUnit * 75
    implicitHeight: column.implicitHeight + 36 + 92

    Rectangle {
        anchors.fill: parent
        radius: CortetsuDesign.radiusSurface
        color: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.82)
        border.width: 1
        border.color: Qt.alpha(CortetsuDesign.colorPrimary, 0.35)
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingStandard

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: CortetsuDesign.spacingUnit * 33
            Layout.preferredHeight: CortetsuDesign.spacingUnit * 33
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.alpha(CortetsuDesign.colorSumi, 0.4)
                // The note only when there is no cover at all; while the next
                // track's cover loads, the disc stays as it is.
                CortetsuIcon {
                    anchors.centerIn: parent
                    visible: cover.status === Image.Error || String(cover.source).length === 0
                    text: "music_note"
                    iconSize: 56
                    color: CortetsuDesign.colorOnPrimaryContainer
                }
            }
            CortetsuRoundedImage {
                id: cover
                anchors.fill: parent
                radius: width / 2
                source: root.concealed ? "" : Players.getArtUrl(root.player)
            }
        }
        CortetsuText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.concealed ? qsTr("Aplicación privada") : root.player?.trackTitle || qsTr("Sin título")
            textSize: CortetsuTypography.titleSmallPx
            font.weight: Font.DemiBold
            color: CortetsuDesign.colorOnPrimaryContainer
            elide: Text.ElideRight
        }
        CortetsuText {
            Layout.fillWidth: true
            Layout.topMargin: -6
            horizontalAlignment: Text.AlignHCenter
            text: root.concealed ? "" : root.player?.trackArtist || Players.getIdentity(root.player)
            textSize: CortetsuTypography.bodySmallPx
            color: CortetsuDesign.colorOnPrimaryContainer
            elide: Text.ElideRight
        }
        CortetsuMediaTransport {
            Layout.alignment: Qt.AlignHCenter
            spacing: CortetsuDesign.spacingStandard
            player: root.player
            compact: false
            pill: true
            tabFocus: false
            emphasised: true
            onOperated: root.handBackFocus()
        }
    }

    // Keeps the position fresh while the lock shows; MPRIS only reports it
    // when asked.
    Timer {
        running: root.visible && !!root.player?.isPlaying
        interval: 1000
        repeat: true
        onTriggered: root.player.positionChanged()
    }
    Component.onCompleted: Lyrics.consumers += 1
    Component.onDestruction: Lyrics.consumers -= 1

    // The foot: the line being sung, then a real seek bar (drag or click to
    // move through the track, when the player allows it) with its times.
    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingCompact

        CortetsuText {
            objectName: "lockLyricLine"
            width: parent.width
            visible: text.length > 0
            text: root.concealed ? "" : Lyrics.currentLine
            horizontalAlignment: Text.AlignHCenter
            textSize: CortetsuTypography.bodySmallPx
            font.italic: true
            color: CortetsuDesign.colorOnPrimaryContainer
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            readonly property real length: root.player?.length ?? 0
            readonly property real progress: length > 0 ? Math.min(1, (root.player?.position ?? 0) / length) : 0

            CortetsuText {
                text: MediaTime.clock(seek.pressed ? seek.preview * parent.length : (root.player?.position ?? 0))
                textSize: CortetsuTypography.labelSmallPx
                font.features: ({ "tnum": 1 })
                color: CortetsuDesign.colorOnPrimaryContainer
            }
            Item {
                id: seekBox
                Layout.fillWidth: true
                Layout.preferredHeight: CortetsuDesign.spacingUnit * 5
                readonly property real shown: seek.pressed ? seek.preview : parent.progress
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: CortetsuDesign.spacingUnit
                    radius: height / 2
                    color: Qt.alpha(CortetsuDesign.colorOnPrimaryContainer, 0.3)
                    Rectangle {
                        width: parent.width * seekBox.shown
                        height: parent.height
                        radius: height / 2
                        color: CortetsuDesign.colorOnPrimaryContainer
                    }
                }
                Rectangle {
                    objectName: "lockSeekKnob"
                    width: seek.pressed || seek.containsMouse ? 14 : 10
                    height: width
                    radius: width / 2
                    x: parent.width * seekBox.shown - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: CortetsuDesign.colorOnPrimaryContainer
                }
                MouseArea {
                    id: seek
                    objectName: "lockSeek"
                    anchors.fill: parent
                    enabled: !!root.player?.canSeek && (root.player?.length ?? 0) > 0
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    property real preview: 0
                    function at(x: real): real { return Math.max(0, Math.min(1, x / width)); }
                    onPressed: mouse => preview = at(mouse.x)
                    onPositionChanged: mouse => { if (pressed) preview = at(mouse.x); }
                    onReleased: mouse => {
                        root.player.position = at(mouse.x) * root.player.length;
                        root.handBackFocus();
                    }
                }
            }
            CortetsuText {
                text: MediaTime.clock(parent.length)
                textSize: CortetsuTypography.labelSmallPx
                font.features: ({ "tnum": 1 })
                color: CortetsuDesign.colorOnPrimaryContainer
            }
        }
    }
}
