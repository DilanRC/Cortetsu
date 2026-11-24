import QtQuick
import QtQuick.Controls
import "../../theme"

Dialog {
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(480, parent?.width ?? 480)
    modal: true
    palette.window: CortetsuDesign.colorSurfaceHigh
    palette.windowText: CortetsuDesign.colorOnSurface
    palette.base: CortetsuDesign.colorSurfaceHigh
    palette.text: CortetsuDesign.colorOnSurface
    palette.button: CortetsuDesign.colorSurfaceGlassStrong
    palette.buttonText: CortetsuDesign.colorOnSurface
    palette.highlight: CortetsuDesign.colorSecondaryContainer
    palette.highlightedText: CortetsuDesign.colorOnSurface
    background: Rectangle {
        color: CortetsuDesign.colorSurfaceHigh
        radius: CortetsuDesign.radiusMedium
        border.color: CortetsuDesign.colorOutlineVariant
    }
}
