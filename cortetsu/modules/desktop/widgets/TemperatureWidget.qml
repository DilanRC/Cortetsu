pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"

// CPU temperature and one line per GPU.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    ServiceUse { target: Cpu; active: widget.live }
    ServiceUse { target: Gpu; active: widget.live }
    CortetsuText {
        text: Cpu.temperature > 0 ? qsTr("CPU · %1 °C").arg(Math.round(Cpu.temperature))
            : qsTr("CPU · sin lectura")
    }
    Repeater {
        model: Gpu.devices
        delegate: CortetsuText {
            required property var modelData
            Layout.fillWidth: true
            text: Number.isFinite(modelData.temp_c) ? qsTr("%1 · %2 °C").arg(modelData.vendor).arg(Math.round(modelData.temp_c))
                : modelData.state === "suspended" ? qsTr("%1 · en reposo").arg(modelData.vendor)
                : qsTr("%1 · sin lectura").arg(modelData.vendor)
            elide: Text.ElideRight
        }
    }
}
