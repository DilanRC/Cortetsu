import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

// One Material Symbols glyph. The theme picks the family and the weight of the
// stroke; the caller, the size and whether it is filled. Filled means chosen or
// switched on, never decoration.
Text {
    id: root

    property int iconSize: CortetsuTypography.iconMediumPx
    property real fill: 0
    property int grade: 0
    property bool animate: false
    // The stroke is drawn for a size: one meant for 24 px comes out heavy at 44
    // and weak at 18. Three steps, not one per size, because Qt opens the font
    // again for every combination of axes.
    readonly property int opticalSize: iconSize <= 20 ? 20 : iconSize <= 30 ? 24 : 40
    property font fontStyle: Qt.font({
        family: CortetsuDesign.fontIcon,
        pixelSize: iconSize,
        variableAxes: {
            FILL: fill,
            GRAD: grade,
            opsz: opticalSize,
            wght: CortetsuDesign.iconWeight
        }
    })

    color: CortetsuDesign.colorOnSurface
    font: fontStyle
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
    antialiasing: true

    Behavior on text {
        enabled: root.animate
        SequentialAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: CortetsuDesign.motionFastMs }
            PropertyAction {}
            NumberAnimation { target: root; property: "opacity"; to: 1; duration: CortetsuDesign.motionStandardMs }
        }
    }
}
