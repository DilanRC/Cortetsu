pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"

// What the mini OSD shows first, in every variant: the icon in a disc of its
// own tone, so the kind reads before the words do, or the cover of the track
// when the player gives one. A missing or broken image falls back to the disc.
Item {
    id: root

    required property MiniReading reading

    implicitWidth: 40
    implicitHeight: 40

    Rectangle {
        anchors.fill: parent
        visible: !cover.visible
        radius: width / 2
        color: Qt.alpha(root.reading.tone, root.reading.attention ? 0.20 : 0.16)
        border.width: 1
        border.color: Qt.alpha(root.reading.tone, 0.34)

        CortetsuIcon {
            anchors.centerIn: parent
            iconSize: 20
            text: root.reading.icon
            color: root.reading.attention ? CortetsuDesign.colorVermillion
                : root.reading.muted || !root.reading.available ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface
        }
    }

    CortetsuRoundedImage {
        id: cover
        objectName: "osdCover"
        anchors.fill: parent
        visible: root.reading.kind === "media" && root.reading.art.length > 0 && status === Image.Ready
        source: root.reading.kind === "media" ? root.reading.art : ""
        radius: width / 2
    }
}
