import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// One reading of the machine under the password (Nebula's UsageCard): the
// card fills from the bottom to the value, with a slow wave on its surface,
// and says its name, value and a detail. `fraction` < 0 means no reading:
// the card stays empty. `fill` may be any colour of the scheme.
Item {
    id: root

    property string label: ""
    property string icon: ""
    property string text: "—"
    property string subText: ""
    property real fraction: -1
    property color fill: CortetsuDesign.colorPrimary
    default property alias extra: custom.data

    readonly property real level: Math.max(0, Math.min(1, fraction))
    // The lock's slow clock in ms (LockClock). The wave only exists on a card
    // that is neither empty nor full; the others hold still at 0, so the clock
    // changes nothing they show.
    property real clockMs: 0
    readonly property int wavePeriodMs: 4000
    readonly property bool waving: root.fraction > 0.01 && root.fraction < 0.99
    readonly property real wave: waving ? (clockMs % wavePeriodMs) / wavePeriodMs * Math.PI * 2 : 0

    implicitWidth: CortetsuDesign.spacingUnit * 44
    implicitHeight: CortetsuDesign.spacingUnit * 30

    Rectangle {
        id: card
        anchors.fill: parent
        radius: CortetsuDesign.radiusSurface
        color: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.9)
        border.width: 1
        border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.08)
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.fraction < 0 ? 0 : Math.max(0, parent.height * root.level + 4 * Math.sin(root.wave))
            // The card clips square; the fill keeps its rounded bottom.
            radius: card.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(root.fill, 1.12) }
                GradientStop { position: 1; color: root.fill }
            }
        }
    }

    readonly property color fillInk: CortetsuDesign.readable(CortetsuDesign.colorOnSurface, [root.fill, Qt.lighter(root.fill, 1.12)])
    readonly property color ink: root.fraction >= 0 && root.level > 0.1 ? root.fillInk : CortetsuDesign.colorOnSurface
    readonly property color headInk: root.fraction >= 0 && root.level > 0.72 ? root.fillInk : CortetsuDesign.colorOnSurfaceVariant

    Row {
        x: CortetsuDesign.spacingComfortable
        y: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingCompact
        Rectangle {
            width: CortetsuDesign.spacingSpacious
            height: width
            radius: height / 2
            color: Qt.alpha(root.fill, 0.28)
            CortetsuIcon {
                // Fill the disc and centre the glyph in it: the icon font's
                // own box is not square, so centring the item was off.
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.icon
                iconSize: 15
                color: root.headInk
            }
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            textSize: CortetsuTypography.labelSmallPx
            color: root.headInk
            width: Math.min(implicitWidth, root.width - CortetsuDesign.spacingComfortable * 2 - CortetsuDesign.spacingSpacious - CortetsuDesign.spacingCompact)
            elide: Text.ElideRight
        }
    }
    Column {
        x: CortetsuDesign.spacingComfortable
        anchors.bottom: parent.bottom
        anchors.bottomMargin: CortetsuDesign.spacingStandard
        CortetsuText {
            text: root.text
            textSize: CortetsuTypography.titleMediumPx
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            color: root.ink
        }
        CortetsuText {
            visible: text.length > 0
            text: root.subText
            textSize: CortetsuTypography.labelSmallPx
            color: Qt.alpha(root.ink, 0.75)
        }
    }
    Item {
        id: custom
        anchors.fill: parent
    }
}
