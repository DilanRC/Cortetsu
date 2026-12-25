import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

// An application's own icon, or a Material glyph when there is none or its
// file cannot be read. Never a broken image. The name beside it says the same,
// so it stays out of the accessibility tree.
Item {
    id: root

    property string source: ""
    property string glyph: ""
    property int size: CortetsuTypography.iconMediumPx
    property int glyphSize: size
    property color color: CortetsuDesign.colorOnSurfaceMuted
    property int fill: 0
    readonly property bool pictured: root.source.length > 0 && image.status !== Image.Error

    implicitWidth: root.size
    implicitHeight: root.size

    // Synchronous: the icon theme's loader is not thread-safe.
    Image {
        id: image
        objectName: "appIconImage"
        anchors.fill: parent
        visible: root.pictured
        source: root.source
        sourceSize: Qt.size(Math.ceil(root.size * Screen.devicePixelRatio), Math.ceil(root.size * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }

    CortetsuIcon {
        objectName: "appIconGlyph"
        anchors.centerIn: parent
        visible: !root.pictured
        text: root.glyph
        color: root.color
        fill: root.fill
        iconSize: root.glyphSize
    }
}
