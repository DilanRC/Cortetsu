import QtQuick
import "../CortetsuTypography.js" as CortetsuTypography

// A Material Symbols glyph with the FILL axis on: the original's stars,
// hearts and trophies are solid, CortetsuIcon's are outlines.
Text {
    property int iconSize: CortetsuTypography.iconSmallPx
    property real fillAxis: 1
    font.family: CortetsuTypography.iconFamily
    font.pixelSize: iconSize
    font.variableAxes: ({ "FILL": fillAxis })
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
