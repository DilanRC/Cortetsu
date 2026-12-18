import QtQuick
import "WeTheme.js" as We

// `.userPropertyDivider-fade`: 17 px tall, a 1 px line that fades in and out.
Item {
    width: parent ? parent.width : 0
    height: 17
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 1
        opacity: 0.22
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.18; color: We.text }
            GradientStop { position: 0.82; color: We.text }
            GradientStop { position: 1; color: "transparent" }
        }
    }
}
