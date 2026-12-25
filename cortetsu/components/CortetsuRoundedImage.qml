import QtQuick
import QtQuick.Effects

// An image cropped to fill a rounded rectangle. It decodes at the size it is
// shown, never at the file's full resolution.
Item {
    id: root
    property alias source: image.source
    property real radius: 0
    property real decodeScale: 2
    property bool cache: false
    readonly property alias status: image.status

    Image {
        id: image
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: root.cache
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.ceil(root.width * root.decodeScale)
        sourceSize.height: Math.ceil(root.height * root.decodeScale)
    }

    Rectangle {
        id: mask
        // The objectNames "mask" and "effect" are a test contract
        // (test-cortetsu-masked-layers-runtime.py); CortetsuGrain.qml repeats the pattern.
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
        source: image
        maskEnabled: maskSource !== null
        // Taken again on every show: an effect that got the mask while its layer
        // was off keeps drawing nothing once the layer is on.
        maskSource: mask.layer.enabled ? mask : null
    }
}
