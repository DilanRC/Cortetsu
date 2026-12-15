import QtQuick
import "../theme"

// Every popout sits on the ink material (CortetsuInkPanel), with the popup
// strengths of ui.toml's [material]. The panel is the first child, so the
// popout's own content always paints above it. The surface itself only
// keeps the shape and the hairline edge, so focus and hover outlines of
// CortetsuSurface still work.
CortetsuSurface {
    id: root

    property color popupColor: "transparent"
    property real popupRadius: CortetsuDesign.radiusLarge
    property real grain: CortetsuDesign.materialPopupGrain

    radiusValue: root.popupRadius
    baseColor: root.popupColor
    outlined: true
    outlineColor: Qt.alpha(CortetsuDesign.colorWashi, CortetsuDesign.materialHairlineAlpha)

    CortetsuInkPanel {
        anchors.fill: parent
        z: -1
        radius: root.radius
        washX: 0.08
        washAlpha: CortetsuDesign.materialPopupWashAlpha
        grain: root.grain
        hairline: false
        // A popout is read, not glanced at: measured over a text window in
        // the real session, the shared 0.82 ground let the window's text
        // show through its rows. Popouts keep a floor of 0.94; the theme
        // can still make them more opaque, and islands keep the lighter one.
        groundAlpha: Math.max(CortetsuDesign.materialGroundAlpha * transparencyFactor, 0.94)
    }
}
