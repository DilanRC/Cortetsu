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
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        source: image
        maskEnabled: true
        maskSource: mask
    }
}
