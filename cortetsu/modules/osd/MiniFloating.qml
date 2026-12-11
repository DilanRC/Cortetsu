pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// The floating variant of the transient OSD: a narrow upright slab on the
// side of the screen, away from the top centre where windows keep their
// titles and tabs. A level reads bottom to top, as a fader does; a state
// (microphone, power profile, media) is its icon, or the cover, and one
// word. The name of the device or the track stays in the accessible name:
// this variant trades it for room. What it shows comes from MiniReading.
MiniReading {
    id: root

    // Wide enough for the longest state word ("Reproduciendo") at its size,
    // and wider as the text scale grows, so the word keeps the chosen size;
    // a longer translation shrinks to fit instead of being cut.
    readonly property real slabWidth: Math.round(104 * Math.max(1,
        CortetsuConfig.textPx(CortetsuTypography.labelSmallPx) / CortetsuTypography.labelSmallPx,
        CortetsuConfig.textPx(CortetsuTypography.bodySmallPx) / CortetsuTypography.bodySmallPx))
    // The level track: as long as the capsule's is wide, upright.
    readonly property real trackLength: 132

    implicitWidth: slabWidth
    implicitHeight: column.implicitHeight + CortetsuDesign.spacingStandard * 2

    // The theme's large radius, as the other floating surfaces: fully round
    // ends (half of 104 px) would curve into the words at either end.
    CortetsuPopupSurface {
        anchors.fill: parent
    }

    ColumnLayout {
        id: column
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: root.slabWidth - CortetsuDesign.spacingCompact * 2
        spacing: CortetsuDesign.spacingCompact

        MiniGlyph {
            Layout.alignment: Qt.AlignHCenter
            reading: root
        }

        // The level, filled from the bottom.
        Rectangle {
            id: track
            objectName: "osdTrack"
            visible: root.level
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 6
            Layout.preferredHeight: root.trackLength
            radius: width / 2
            color: CortetsuDesign.colorSurfaceHigh

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height * root.presentedProgress
                radius: width / 2
                color: root.tone
            }
        }

        CortetsuText {
            objectName: "osdAmount"
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.amount
            textSize: root.level ? CortetsuTypography.bodySmallPx : CortetsuTypography.labelSmallPx
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 8
            color: root.attention ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
        }
    }
}
