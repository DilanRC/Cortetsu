import QtQuick
import QtQuick.Effects

// Paper grain over a rounded area. The texture tiles; the mask keeps it
// inside the corners. It is static, so the layer renders once.
Item {
    id: root
    property real radius: 0
    property real strength: 0.07
    // Paper grain by default; Kurogane tiles brushed steel instead.
    property url texture: Qt.resolvedUrl("../assets/texture/grain.png")

    Image {
        id: grain
        anchors.fill: parent
        // Relative to this file, so it loads without Quickshell (qmltestrunner).
        source: root.texture
        fillMode: Image.Tile
        visible: false
        smooth: false
    }

    Rectangle {
        id: mask
        // The objectNames "mask" and "effect" are a test contract
        // (test-cortetsu-masked-layers-runtime.py); CortetsuRoundedImage.qml repeats the pattern.
        objectName: "mask"
        anchors.fill: parent
        radius: root.radius
        visible: false
        // The mask layer exists only while something shows it: a hidden
        // instance (a tile off screen, a closed page) holds no texture.
        layer.enabled: root.visible
    }

    MultiEffect {
        objectName: "effect"
        anchors.fill: parent
        visible: root.visible
        source: grain
        maskEnabled: maskSource !== null
        // Taken again on every show (CortetsuRoundedImage.qml).
        maskSource: mask.layer.enabled ? mask : null
        opacity: root.strength
    }
}
