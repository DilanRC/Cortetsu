pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// The minimal variant of the transient OSD: a small pill with the icon and
// the amount, where the capsule sits, covering the least of the screen. The
// pill is the meter: a level fills it from the left in its tone, so there is
// no track and no name (the name stays in the accessible name). A state
// (microphone, power profile, media) is its icon and one word, with no fill.
// What it shows comes from MiniReading.
MiniReading {
    id: root

    readonly property real pillHeight: Math.round(40 * Math.max(1,
        CortetsuConfig.textPx(CortetsuTypography.bodySmallPx) / CortetsuTypography.bodySmallPx))

    // The icon of the other variants' glyph, without its disc.
    readonly property int iconPx: 20
    // The level's tint: the tone, soft enough for the words on it to read.
    readonly property real fillAlpha: 0.24

    // As wide as the icon and the amount. A level keeps one width while it
    // moves or is muted ("100%" and "Silenciado" measured), so the pill does
    // not jump under the key being held. Never under 112: a short state word
    // ("Activo") would leave too short a pill to read as a meter.
    implicitWidth: Math.max(112, CortetsuDesign.spacingStandard * 2 + root.iconPx + CortetsuDesign.spacingCompact
        + Math.ceil(Math.max(amount.implicitWidth,
            root.level ? Math.max(widest.advanceWidth, silenced.advanceWidth) : 0)))
    implicitHeight: root.pillHeight

    CortetsuPopupSurface {
        id: pill
        anchors.fill: parent
        popupRadius: height / 2

        // The level: the pill fills from the left, round at both ends.
        Rectangle {
            objectName: "osdTrack"
            visible: root.level && root.presentedProgress > 0
            width: pill.height + (pill.width - pill.height) * root.presentedProgress
            height: pill.height
            radius: height / 2
            color: Qt.alpha(root.tone, root.fillAlpha)
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: CortetsuDesign.spacingCompact

            CortetsuIcon {
                iconSize: root.iconPx
                text: root.icon
                color: root.attention ? CortetsuDesign.colorVermillion
                    : root.muted || !root.available ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface
            }

            CortetsuText {
                id: amount
                objectName: "osdAmount"
                text: root.amount
                textSize: CortetsuTypography.bodySmallPx
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: root.attention ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurface
            }
        }
    }

    // The widest words a level shows, measured in the amount's font.
    TextMetrics {
        id: widest
        font: amount.font
        text: "100%"
    }
    TextMetrics {
        id: silenced
        font: amount.font
        text: qsTr("Silenciado")
    }
}
