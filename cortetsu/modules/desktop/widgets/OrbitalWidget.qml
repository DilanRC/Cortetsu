pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"

// The animated wallpaper of the widget's monitor, and the way into Orbital.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: orbital
    readonly property string monitor: DesktopWidgets.ownerScreen(widget.item)
    readonly property var output: Orbital.output(monitor)

    CortetsuText {
        Layout.fillWidth: true
        text: orbital.output.state === "active" ? qsTr("Fondo animado en reproducción")
            : orbital.output.state === "paused" ? qsTr("Fondo animado en pausa")
            : orbital.output.state === "error" ? qsTr("Error de reproducción")
            : qsTr("Fondo estático")
        elide: Text.ElideRight
    }
    CortetsuText {
        Layout.fillWidth: true
        text: orbital.output.selection?.location?.split("/").pop() || orbital.monitor
        color: CortetsuDesign.colorOnSurfaceVariant
        elide: Text.ElideRight
    }
    CortetsuButton {
        compact: true
        disabled: widget.editing
        label: qsTr("Abrir Orbital")
        icon: "open_in_new"
        onClicked: {
            const screen = Quickshell.screens.find(item => item.name === orbital.monitor);
            if (!screen)
                return;
            Orbital.requestSteam(orbital.monitor);
            WallpaperController.open(screen);
        }
    }
}
