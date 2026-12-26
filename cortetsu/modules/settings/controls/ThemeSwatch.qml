import QtQuick
import "../../../components"
import "../../../theme"
import "../../../theme/ThemeProfiles.js" as Profiles
import "../../../theme/CortetsuDesignDefaults.js" as Defaults

// A theme at a glance, for a long list: its panel, two letters in its heading
// face, an icon in its own family and its accent. Without texture or layers,
// because sixteen of these show at once; ThemePreview is the faithful one.
Rectangle {
    id: root

    required property string themeId
    readonly property var t: Profiles.tokens(themeId)

    function token(name) {
        return t[name] !== undefined ? t[name] : Defaults[name];
    }

    CortetsuIconFont {
        id: iconFont
        hand: root.token("iconHand")
    }

    // The card around it says the name; nothing in here is read aloud.
    Accessible.ignored: true
    height: 64
    radius: CortetsuDesign.radiusSmall
    color: token("colorSumi")
    clip: true

    Rectangle {
        x: 14
        y: 12
        width: parent.width
        height: parent.height
        radius: root.token("radiusLarge")
        color: root.token("colorSurface")
        border.width: 1
        border.color: Qt.alpha(root.token("colorOnSurface"), Math.max(0.1, root.token("materialHairlineAlpha")))

        Text {
            id: letters
            x: 16
            y: 10
            text: "Aa"
            Accessible.ignored: true
            color: root.token("colorOnSurface")
            font.family: root.token("fontHeading")
            font.weight: root.token("headingWeight")
            font.pixelSize: 22
        }

        Text {
            anchors.left: letters.right
            anchors.leftMargin: 12
            anchors.verticalCenter: letters.verticalCenter
            text: "palette"
            Accessible.ignored: true
            color: root.token("colorOnSurfaceVariant")
            font: iconFont.glyph(text, 20, false) ?? Qt.font({ family: root.token("fontIcon"), pixelSize: 20, variableAxes: { wght: root.token("iconWeight"), opsz: 20 } })
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 28
            anchors.verticalCenter: letters.verticalCenter
            width: 34
            height: 18
            radius: root.token("materialStyle") === 2 ? 2 : height / 2
            color: root.token("colorPrimary")
        }
    }
}
