import QtQuick
import QtQuick.Shapes
import "../theme"
import "../modules"

// The material every large surface sits on: the dashboard, the session,
// Settings, Quick Settings and every popout (through CortetsuPopupSurface).
// Its strengths are the material.* tokens and its identity is
// CortetsuDesign.materialStyle, so a theme changes them all at once:
//
//   0 Ink       sumi ground, a wash of the accent bleeding from one corner,
//               paper grain and a hairline edge.
//   1 Washi     warm paper lit from above, visible fibres, a soft shadow
//               under it and almost no edge: the sheet is told apart from
//               the desk by light, not by a line.
//   2 Kurogane  matte steel darkening downwards, brushed streaks, a crisp
//               outline with a bevel highlight and corner marks.
//
// Every layer is static: no animation and no shader runs while it shows.
Item {
    id: root
    property real radius: CortetsuDesign.radiusSurface
    property int style: CortetsuDesign.materialStyle
    property color ground: CortetsuDesign.colorSumi
    // "Superficies transparentes" thins the ground by the material's
    // transparency factor, the same one CortetsuSurface uses. The wash
    // thins with it: the wallpaper now tints the ink itself, and a full wash
    // on top lifted a light wallpaper's ground past AA for secondary text.
    readonly property real transparencyFactor: CortetsuConfig.forScreen({ name: Screen.name, model: Screen.model, serialNumber: Screen.serialNumber }, "transparencyEnabled") ? CortetsuDesign.materialTransparencyFactor : 1
    property real groundAlpha: CortetsuDesign.materialGroundAlpha * transparencyFactor
    property color wash: CortetsuDesign.colorPrimary
    property real washAlpha: CortetsuDesign.materialWashAlpha
    // Where the wash bleeds from, in fractions of the panel.
    property real washX: 0.05
    property real washY: 0.0
    // How far the wash reaches, as a fraction of the panel's longer side.
    // 0.5 from the centre fades out exactly at the edge of a round panel.
    property real washReach: root.washi ? 0.6 : 0.75
    property real grain: CortetsuDesign.materialGrain
    property bool hairline: true
    property color edge: CortetsuDesign.colorWashi
    property color accent: CortetsuDesign.colorIndicator
    property real shadowAlpha: CortetsuDesign.materialShadowAlpha
    // Corner marks belong to panels, not to chips and small cards.
    property bool marks: width >= 240 && height >= 120

    readonly property bool ink: style === 0
    readonly property bool washi: style === 1
    readonly property bool steel: style === 2

    // Washi: a shadow falling below the sheet, wider and fainter outwards.
    Repeater {
        model: root.washi && root.shadowAlpha > 0 ? 3 : 0
        Rectangle {
            required property int index
            readonly property real spread: 2 + index * 4
            x: -spread / 2
            y: -spread / 2 + 2 + index * 2
            width: root.width + spread
            height: root.height + spread
            radius: root.radius + spread / 2
            color: Qt.alpha(CortetsuDesign.colorOnSurface, root.shadowAlpha * (0.5 - index * 0.14) * root.transparencyFactor)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(root.ground, root.groundAlpha)
        visible: root.ink
    }

    // Paper and steel are lit: the ground is a vertical gradient. Paper
    // brightens at the top edge; steel darkens towards its foot.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        visible: !root.ink
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.alpha(root.washi ? Qt.lighter(root.ground, 1.035) : Qt.lighter(root.ground, 1.22), root.groundAlpha)
            }
            GradientStop {
                position: root.washi ? 0.35 : 0.5
                color: Qt.alpha(root.ground, root.groundAlpha)
            }
            GradientStop {
                position: 1
                color: Qt.alpha(root.washi ? Qt.darker(root.ground, 1.025) : Qt.darker(root.ground, 1.18), root.groundAlpha)
            }
        }
    }

    Shape {
        anchors.fill: parent
        visible: root.washAlpha > 0
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.width * root.washX; centerY: root.height * root.washY
                focalX: centerX; focalY: centerY
                centerRadius: Math.max(root.width, root.height) * root.washReach
                GradientStop { position: 0; color: Qt.alpha(root.wash, root.washAlpha * root.transparencyFactor) }
                GradientStop { position: 0.5; color: Qt.alpha(root.wash, root.washAlpha * root.transparencyFactor * 0.35) }
                GradientStop { position: 1; color: "transparent" }
            }
            PathRectangle { x: 0; y: 0; width: root.width; height: root.height; radius: root.radius }
        }
    }

    // Grain is a tiled image, a mask layer and an effect: built only while it
    // draws (a panel with `grain: 0`, such as the lock sky's clouds, has none).
    Loader {
        anchors.fill: parent
        active: root.grain > 0
        sourceComponent: CortetsuGrain {
            radius: root.radius
            strength: root.grain
            texture: root.steel ? Qt.resolvedUrl("../assets/texture/brushed.png") : Qt.resolvedUrl("../assets/texture/grain.png")
        }
    }

    // Ink and Washi: one hairline. On paper it is barely there.
    Rectangle {
        anchors.fill: parent
        visible: root.hairline && !root.steel
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.edge, CortetsuDesign.materialHairlineAlpha)
    }

    // Ink: glass catches light along its top edge, brightest in the middle
    // and gone before the corners.
    Rectangle {
        visible: root.ink && root.hairline
        x: root.radius
        width: root.width - root.radius * 2
        y: 0
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.alpha(Qt.tint(CortetsuDesign.colorWashi, Qt.alpha(root.wash, 0.35)), 0.32 * root.transparencyFactor) }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // Washi: the top edge of the sheet catches the light. The light is the
    // lighter of the two paper tones: Washi's own `colorWashi` is its dark
    // ink, and as a highlight it drew a black line across every panel.
    Rectangle {
        readonly property color light: CortetsuDesign.luminance(CortetsuDesign.colorTetsu) > CortetsuDesign.luminance(CortetsuDesign.colorWashi)
            ? CortetsuDesign.colorTetsu : CortetsuDesign.colorWashi
        visible: root.washi
        x: root.radius
        width: root.width - root.radius * 2
        y: 1
        height: 1
        color: Qt.alpha(light, 0.7 * root.transparencyFactor)
    }

    // Kurogane: a precise outline, a bevel highlight just inside it, and
    // short marks at the corners in the accent.
    Rectangle {
        anchors.fill: parent
        visible: root.steel && root.hairline
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.95)
    }

    Rectangle {
        visible: root.steel
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.radius - 1)
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.05)
    }

    Rectangle {
        visible: root.steel
        x: root.radius + 1
        width: root.width - root.radius * 2 - 2
        y: 1
        height: 1
        color: Qt.alpha(CortetsuDesign.colorWashi, 0.14)
    }

    Repeater {
        model: root.steel && root.marks ? 4 : 0
        Item {
            id: corner
            required property int index
            readonly property bool atRight: index % 2 === 1
            readonly property bool atBottom: index >= 2
            readonly property real inset: Math.max(5, root.radius * 0.6)
            width: 12
            height: 12
            x: atRight ? root.width - width - inset : inset
            y: atBottom ? root.height - height - inset : inset

            Rectangle {
                width: parent.width
                height: 1
                y: corner.atBottom ? parent.height - 1 : 0
                color: Qt.alpha(root.accent, 0.7)
            }
            Rectangle {
                width: 1
                height: parent.height
                x: corner.atRight ? parent.width - 1 : 0
                color: Qt.alpha(root.accent, 0.7)
            }
        }
    }
}
