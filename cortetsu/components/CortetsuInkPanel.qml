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
//   3 Lacquer   a polished dark ground: one still reflection crossing the
//               top corner and an edge in the accent, like a gold rim.
//   4 Cloth     dyed cotton: the weave shows, and a running stitch in the
//               accent follows the edge of a panel.
//   5 Ceramic   glaze over clay: lit from above, a fine crackle, a bright
//               rim inside the edge and a soft shadow under it.
//
// Every layer is static: no animation and no shader runs while it shows.
Item {
    id: root
    // The whole ground of a desktop window. The compositor rounds it, draws its
    // border and its shadow, as with any application: a frame of our own inside
    // that one reads as a panel in a box.
    property bool windowed: false
    property real radius: windowed ? 0 : CortetsuDesign.radiusSurface
    property int style: CortetsuDesign.materialStyle
    property color ground: CortetsuDesign.colorSumi
    // "Superficies transparentes" thins the ground by the material's
    // transparency factor, the same one CortetsuSurface uses. The wash
    // thins with it: the wallpaper now tints the ink itself, and a full wash
    // on top lifted a light wallpaper's ground past AA for secondary text.
    property real transparencyFactor: CortetsuConfig.forScreen({ name: Screen.name, model: Screen.model, serialNumber: Screen.serialNumber }, "transparencyEnabled") ? CortetsuDesign.materialTransparencyFactor : 1
    property real groundAlpha: Math.max(CortetsuDesign.materialGroundAlpha * transparencyFactor,
        blurred ? CortetsuGlass.floor : CortetsuGlass.clearFloor)
    // The compositor blurs what is behind a translucent ground (GlassRegion).
    readonly property bool blurred: CortetsuConfig.windows?.blurEnabled !== false
    readonly property bool glass: blurred && groundAlpha > 0 && groundAlpha < 1
    property color wash: CortetsuDesign.colorPrimary
    property real washAlpha: CortetsuDesign.materialWashAlpha
    // Where the wash bleeds from, in fractions of the panel.
    property real washX: 0.05
    property real washY: 0.0
    // How far the wash reaches, as a fraction of the panel's longer side.
    // 0.5 from the centre fades out exactly at the edge of a round panel.
    property real washReach: root.washi ? 0.6 : 0.75
    property real grain: CortetsuDesign.materialGrain
    property bool hairline: !windowed
    property real hairlineAlpha: CortetsuDesign.materialHairlineAlpha
    property color outline: CortetsuDesign.colorOutlineVariant
    property color edge: CortetsuDesign.colorWashi
    property color accent: CortetsuDesign.colorIndicator
    property real shadowAlpha: windowed ? 0 : CortetsuDesign.materialShadowAlpha
    // Corner marks belong to panels, not to chips and small cards.
    property bool marks: !windowed && width >= 240 && height >= 120

    readonly property bool ink: style === 0
    readonly property bool washi: style === 1
    readonly property bool steel: style === 2
    readonly property bool lacquer: style === 3
    readonly property bool cloth: style === 4
    readonly property bool ceramic: style === 5
    // Its own ground decides, not the active theme's: a preview draws another.
    readonly property bool lightGround: CortetsuDesign.isLight(root.ground)
    // What a lit edge is drawn in. On a light ground the text colour is dark,
    // and as a highlight it draws a black line across the panel.
    readonly property color light: root.lightGround ? Qt.lighter(root.ground, 1.12) : root.edge

    Component.onCompleted: CortetsuGlass.add(root)
    Component.onDestruction: CortetsuGlass.remove(root)

    // Paper and ceramic: a shadow falling below, wider and fainter outwards.
    Repeater {
        model: (root.washi || root.ceramic) && root.shadowAlpha > 0 ? 3 : 0
        Rectangle {
            required property int index
            readonly property real spread: 2 + index * 4
            x: -spread / 2
            y: -spread / 2 + 2 + index * 2
            width: root.width + spread
            height: root.height + spread
            radius: root.radius + spread / 2
            color: Qt.alpha(root.lightGround ? root.edge : Qt.darker(root.ground, 3), root.shadowAlpha * (0.5 - index * 0.14) * root.transparencyFactor)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(root.ground, root.groundAlpha)
        visible: root.ink || root.cloth
    }

    // The rest are lit: the ground is a vertical gradient. Paper and pale
    // glaze brighten at the top edge; steel, lacquer and dark glaze darken
    // towards the foot.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        visible: !root.ink && !root.cloth
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.alpha(root.lightGround ? Qt.lighter(root.ground, 1.035) : Qt.lighter(root.ground, 1.22), root.groundAlpha)
            }
            GradientStop {
                position: root.lightGround ? 0.35 : 0.5
                color: Qt.alpha(root.ground, root.groundAlpha)
            }
            GradientStop {
                position: 1
                color: Qt.alpha(root.lightGround ? Qt.darker(root.ground, 1.025) : Qt.darker(root.ground, 1.18), root.groundAlpha)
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
            texture: Qt.resolvedUrl("../assets/texture/" + (root.steel ? "brushed" : root.cloth ? "weave" : root.ceramic ? "crackle" : "grain") + ".png")
        }
    }

    // Lacquer: the reflection of one window on a polished lid. It stops at a
    // line, because a blurred one would read as fog.
    Loader {
        anchors.fill: parent
        active: root.lacquer
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    x1: 0; y1: 0
                    x2: Math.min(root.width, 520) * 0.62; y2: Math.min(root.width, 520) * 0.5
                    GradientStop { position: 0; color: Qt.alpha(root.edge, 0.085 * root.transparencyFactor) }
                    GradientStop { position: 0.72; color: Qt.alpha(root.edge, 0.028 * root.transparencyFactor) }
                    GradientStop { position: 0.735; color: Qt.alpha(root.edge, 0) }
                    GradientStop { position: 1; color: Qt.alpha(root.edge, 0) }
                }
                PathRectangle { x: 0; y: 0; width: root.width; height: root.height; radius: root.radius }
            }
        }
    }

    // One hairline. On paper it is barely there; on lacquer it is the rim.
    Rectangle {
        anchors.fill: parent
        visible: root.hairline && !root.steel
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.lacquer ? root.accent : root.edge, root.hairlineAlpha * (root.lacquer ? 2 : 1))
    }

    // Cloth: a running stitch inside the edge. Panels only.
    Loader {
        anchors.fill: parent
        active: root.cloth && root.marks
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 1.2
                strokeColor: Qt.alpha(root.accent, 0.42)
                strokeStyle: ShapePath.DashLine
                dashPattern: [5, 4]
                capStyle: ShapePath.FlatCap
                fillColor: "transparent"
                PathRectangle { x: 5; y: 5; width: root.width - 10; height: root.height - 10; radius: Math.max(0, root.radius - 5) }
            }
        }
    }

    // Ceramic: the glaze pools into a bright rim just inside the edge.
    Rectangle {
        visible: root.ceramic && root.hairline
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.radius - 1)
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.light, (root.lightGround ? 0.75 : 0.10) * root.transparencyFactor)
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

    // Washi: the top edge of the sheet catches the light.
    Rectangle {
        visible: root.washi && !root.windowed
        x: root.radius
        width: root.width - root.radius * 2
        y: 1
        height: 1
        color: Qt.alpha(root.light, 0.7 * root.transparencyFactor)
    }

    // Kurogane: a precise outline, a bevel highlight just inside it, and
    // short marks at the corners in the accent.
    Rectangle {
        anchors.fill: parent
        visible: root.steel && root.hairline
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.outline, 0.95)
    }

    Rectangle {
        visible: root.steel && !root.windowed
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.radius - 1)
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.light, root.lightGround ? 0.5 : 0.05)
    }

    Rectangle {
        visible: root.steel && !root.windowed
        x: root.radius + 1
        width: root.width - root.radius * 2 - 2
        y: 1
        height: 1
        color: Qt.alpha(root.light, root.lightGround ? 0.9 : 0.14)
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
