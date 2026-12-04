pragma ComponentBehavior: Bound

import QtQuick
import "../theme"
import "../modules"
import "../modules/CortetsuTypography.js" as CortetsuTypography

Text {
    id: root

    property bool animate: false
    property int textSize: CortetsuTypography.bodyPx

    renderType: Text.NativeRendering
    textFormat: Text.PlainText
    color: CortetsuDesign.colorOnSurface
    font.family: CortetsuDesign.fontUi
    // Scaled by role (Settings > Accessibility > Text size).
    font.pixelSize: CortetsuConfig.textPx(textSize)
    font.weight: Font.Normal

    Behavior on color {
        ColorAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Behavior on text {
        enabled: root.animate

        SequentialAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: CortetsuDesign.motionFastMs }
            PropertyAction {}
            NumberAnimation { target: root; property: "opacity"; to: 1; duration: CortetsuDesign.motionStandardMs }
        }
    }
}
