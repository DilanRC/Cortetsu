pragma ComponentBehavior: Bound

import QtQuick
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../desktop/DesktopLayout.js" as DesktopLayout

// The monitors as they stand, small: the area widgets may use, where each one
// is now (outline) and where the scene would leave it (filled). The rows
// beside it say the same in words.
Item {
    id: root

    property var plan: null
    readonly property var outputs: DesktopScenes.outputs
    readonly property real x0: Math.min(...outputs.map(o => o.x))
    readonly property real y0: Math.min(...outputs.map(o => o.y))
    readonly property real spanX: Math.max(1, Math.max(...outputs.map(o => o.x + o.width)) - x0)
    readonly property real spanY: Math.max(1, Math.max(...outputs.map(o => o.y + o.height)) - y0)
    readonly property real zoom: Math.min(width / spanX, 180 / spanY)

    implicitHeight: outputs.length > 0 ? spanY * zoom : 0
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Mapa de %1 pantallas").arg(outputs.length)

    Repeater {
        model: root.outputs
        delegate: Rectangle {
            id: output
            required property var modelData
            readonly property var area: DesktopLayout.area(modelData.width, modelData.height, modelData.reserved)
            x: (modelData.x - root.x0) * root.zoom
            y: (modelData.y - root.y0) * root.zoom
            width: modelData.width * root.zoom
            height: modelData.height * root.zoom
            radius: CortetsuDesign.radiusSmall
            color: CortetsuDesign.colorSurfaceHigh
            border.width: 1
            border.color: CortetsuDesign.colorOutlineVariant

            Rectangle {
                x: output.area.x0 * root.zoom
                y: output.area.y0 * root.zoom
                width: (output.area.x1 - output.area.x0) * root.zoom
                height: (output.area.y1 - output.area.y0) * root.zoom
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(CortetsuDesign.colorIndicator, 0.4)
            }
            Repeater {
                model: DesktopWidgets.idsFor(output.modelData.name, false)
                delegate: Rectangle {
                    required property string modelData
                    readonly property var box: DesktopLayout.rectFor(DesktopWidgets.entry(modelData) ?? {}, output.modelData.width, output.modelData.height, output.modelData.reserved)
                    x: box.x * root.zoom
                    y: box.y * root.zoom
                    width: box.w * root.zoom
                    height: box.h * root.zoom
                    radius: CortetsuDesign.radiusSmall * root.zoom
                    color: "transparent"
                    border.width: 1
                    border.color: CortetsuDesign.colorOnSurfaceVariant
                }
            }
            Repeater {
                model: root.plan?.boxes[output.modelData.name] ?? []
                delegate: Rectangle {
                    required property var modelData
                    x: modelData.x * root.zoom
                    y: modelData.y * root.zoom
                    width: modelData.w * root.zoom
                    height: modelData.h * root.zoom
                    radius: CortetsuDesign.radiusSmall * root.zoom
                    color: Qt.alpha(CortetsuDesign.colorIndicator, 0.55)
                }
            }
            CortetsuText {
                anchors.centerIn: parent
                text: output.modelData.name
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }
    }
}
