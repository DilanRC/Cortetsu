pragma ComponentBehavior: Bound

import QtQuick
import "../components"
import "../theme"
import "CortetsuTypography.js" as CortetsuTypography
import "HubMetrics.js" as HubMetrics

// What is playing, always in the Hub: the cover, the track and its sound.
// A click plays or pauses, the wheel changes track, and the pointer resting
// on it (or the Menu key) opens the player. A new track widens the island for
// a moment: that is the notice, where the eye already goes for it.
Item {
    id: root

    // A popout or panel opened from this island is showing (CortetsuIsland).
    property bool engaged: false
    property bool vertical: false
    property bool compact: false
    property bool banded: false
    property string tooltipPlacement: "above"

    // null hides the island: { title, artist, art, playing, canStep }
    property var track: null
    // The analyser may run: the Hub is on screen and power is not scarce.
    property bool lively: true
    // Room for the words. It depends on the monitor only, never on another
    // island, so the Hub's layout cannot chase itself.
    property real textRoom: 160
    // A new track may take more than that for a moment.
    property bool roomy: true

    signal toggleRequested()
    signal stepRequested(int direction)
    signal openRequested(real centerX)
    signal hoverRequested(real centerX)
    signal hoverEnded()

    readonly property bool playing: root.track?.playing ?? false
    readonly property string title: root.track?.title ?? ""
    readonly property string artist: root.track?.artist ?? ""
    readonly property var metrics: HubMetrics.of(compact, CortetsuDesign.rowHeight)
    readonly property real thickness: metrics.island
    readonly property int coverSize: thickness - 16
    readonly property bool wordy: !vertical && textRoom >= 60
    readonly property real wordsWidth: Math.min(Math.ceil(Math.max(titleText.implicitWidth, artistText.visible ? artistText.implicitWidth : 0)),
        textRoom * (announcing && roomy ? 1.6 : 1))
    readonly property bool announcing: notice.running
    readonly property real centre: vertical ? height / 2 : width / 2

    visible: root.title.length > 0
    implicitWidth: vertical ? thickness : flow.implicitWidth + 20
    implicitHeight: vertical ? flow.implicitHeight + 20 : thickness
    width: visible || vertical ? implicitWidth : 0
    height: visible || !vertical ? implicitHeight : 0

    onTitleChanged: if (root.playing && root.title.length > 0) notice.restart()
    Timer {
        id: notice
        interval: 4000
    }

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: (root.playing ? qsTr("Pausar %1") : qsTr("Reproducir %1"))
        .arg([root.title, root.artist].filter(part => part.length > 0).join(", "))
    Accessible.onPressAction: root.toggleRequested()
    Keys.onEnterPressed: root.toggleRequested()
    Keys.onReturnPressed: root.toggleRequested()
    Keys.onSpacePressed: root.toggleRequested()
    Keys.onMenuPressed: root.openRequested(root.centre)

    CortetsuIsland {}

    HubFlow {
        id: flow
        vertical: root.vertical
        anchors.centerIn: parent
        spacing: CortetsuDesign.spacingCompact

        Rectangle {
            width: root.coverSize
            height: width
            radius: CortetsuDesign.radiusSmall
            color: CortetsuDesign.colorSurfaceHigh
            CortetsuIcon {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                text: "music_note"
                iconSize: Math.round(root.coverSize * 0.6)
                color: CortetsuDesign.colorOnSurfaceVariant
            }
            CortetsuRoundedImage {
                id: cover
                anchors.fill: parent
                radius: parent.radius
                source: root.track?.art ?? ""
                opacity: root.playing ? 1 : 0.6
            }
            // What a click would do shows over the cover, not beside it.
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: pointer.containsMouse || !root.playing || root.activeFocus
                color: Qt.alpha(CortetsuDesign.colorSumi, 0.62)
                CortetsuIcon {
                    objectName: "hubMediaMark"
                    anchors.centerIn: parent
                    text: root.playing ? "pause" : "play_arrow"
                    fill: 1
                    iconSize: Math.round(root.coverSize * 0.7)
                    color: CortetsuDesign.colorWashi
                }
            }
        }

        Column {
            visible: root.wordy
            width: root.wordsWidth
            CortetsuText {
                id: titleText
                objectName: "hubMediaTitle"
                width: parent.width
                text: root.title
                textSize: CortetsuTypography.bodySmallPx
                font.weight: Font.DemiBold
                color: root.announcing ? CortetsuDesign.colorIndicator : CortetsuDesign.colorWashi
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            CortetsuText {
                id: artistText
                // The compact Hub has the height of one line.
                visible: root.metrics.clockDate && root.artist.length > 0
                width: parent.width
                text: root.artist
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        CortetsuSpectrumView {
            objectName: "hubMediaSpectrum"
            width: 22
            height: Math.round(root.coverSize * 0.62)
            form: "mirror"
            count: 5
            gap: 2
            rest: 3
            active: root.visible && root.playing && root.lively
            from: CortetsuDesign.colorIndicator
            to: CortetsuDesign.colorIndicator
            opacity: root.playing ? 1 : 0.5
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        property real pending: 0
        onContainsMouseChanged: containsMouse ? root.hoverRequested(root.centre) : root.hoverEnded()
        onClicked: event => event.button === Qt.RightButton ? root.openRequested(root.centre) : root.toggleRequested()
        // One track per gesture: a touchpad sends dozens of small deltas.
        onWheel: event => {
            event.accepted = true;
            // The tail of the same gesture.
            if (settle.running) {
                settle.restart();
                return;
            }
            pending += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            if (Math.abs(pending) < 120)
                return;
            root.stepRequested(pending < 0 ? 1 : -1);
            pending = 0;
            settle.restart();
        }
        Timer {
            id: settle
            interval: 400
            onTriggered: pointer.pending = 0
        }
    }
}
