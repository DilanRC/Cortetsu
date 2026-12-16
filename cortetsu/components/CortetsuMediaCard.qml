import QtQuick
import QtQuick.Layouts
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

// A player in one card: cover, title, who is playing and the controls. The
// caller brings the player, how the cover is drawn and the type sizes; the
// controls go under the text or at the end of the row.
RowLayout {
    id: root

    required property var player
    property Component cover
    property real coverSize: 56
    property bool coverVisible: true
    property Component controls
    property bool controlsBelow: false

    property string title: root.player?.trackTitle ?? ""
    property string subtitle: root.player?.trackArtist ?? ""
    property string titleFamily: CortetsuDesign.fontUi
    property int titleWeight: Font.DemiBold
    property int titleSize: CortetsuTypography.bodyLargePx
    property int subtitleSize: CortetsuTypography.bodySmallPx
    property real lineSpacing: 0
    // Without an artist the title takes the middle of the card.
    property bool hideEmptySubtitle: false

    spacing: CortetsuDesign.spacingStandard

    Loader {
        objectName: "mediaCover"
        visible: root.coverVisible
        Layout.preferredWidth: root.coverSize
        Layout.preferredHeight: root.coverSize
        sourceComponent: root.cover
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.lineSpacing
        CortetsuText {
            objectName: "mediaTitle"
            Layout.fillWidth: true
            text: root.title
            font.family: root.titleFamily
            font.weight: root.titleWeight
            textSize: root.titleSize
            elide: Text.ElideRight
        }
        CortetsuText {
            objectName: "mediaSubtitle"
            Layout.fillWidth: true
            text: root.subtitle
            visible: !root.hideEmptySubtitle || text.length > 0
            color: CortetsuDesign.colorOnSurfaceVariant
            textSize: root.subtitleSize
            elide: Text.ElideRight
        }
        Loader {
            active: root.controlsBelow
            visible: active && !!root.player
            sourceComponent: root.controls
        }
    }

    Loader {
        active: !root.controlsBelow
        visible: active && !!root.player
        sourceComponent: root.controls
    }
}
