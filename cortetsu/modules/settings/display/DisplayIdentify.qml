pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// "Identificar": each physical screen shows the number it has in the
// arrangement. Built only while it is shown; it takes no input.
Variants {
    id: root

    required property var outputs
    model: Quickshell.screens

    PanelWindow {
        id: badge

        required property var modelData
        readonly property int number: root.outputs.findIndex(output => output.name === modelData.name) + 1

        screen: modelData
        visible: badge.number > 0
        color: "transparent"
        implicitWidth: 160
        implicitHeight: 160
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        anchors {
            left: true
            bottom: true
        }
        margins {
            left: 32
            bottom: 96
        }
        WlrLayershell.namespace: "cortetsu-display-identify"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            radius: CortetsuDesign.radiusMedium
            color: CortetsuDesign.colorSurfaceHigh
            border.width: 2
            border.color: CortetsuDesign.colorIndicator

            CortetsuText {
                anchors.centerIn: parent
                text: String(badge.number)
                textSize: CortetsuTypography.displaySmallPx
                font.pixelSize: 96
                font.weight: Font.DemiBold
            }
        }
    }
}
