import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "WallpaperKind.js" as WallpaperKind

// What a wallpaper is, as a small icon on a pill with the type as its
// accessible name. `tint` replaces the plain surface (Descubrir paints the
// unplayable ones in vermillion).
Rectangle {
    id: root

    property string type
    property color tint: CortetsuDesign.colorSurfaceHigh
    property color iconColor: CortetsuDesign.colorOnSurface
    readonly property var kind: WallpaperKind.info(root.type)
    readonly property real diameter: CortetsuTypography.iconSmallPx + CortetsuDesign.spacingCompact

    objectName: "cardKind"
    width: root.diameter
    height: root.diameter
    radius: root.diameter / 2
    color: root.tint
    Accessible.role: Accessible.StaticText
    Accessible.name: root.kind.label

    CortetsuIcon {
        anchors.centerIn: parent
        iconSize: CortetsuTypography.iconSmallPx
        text: root.kind.icon
        color: root.iconColor
    }
}
