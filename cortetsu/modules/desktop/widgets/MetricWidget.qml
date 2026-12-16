pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"

// One ring for `cpu`, `memory`, `radeon` or `nvidia`, by the widget's type.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: metric
    readonly property bool cpu: widget.type === "cpu"
    readonly property bool memory: widget.type === "memory"
    readonly property var gpu: metric.cpu || metric.memory ? null
        : Gpu.devices.find(item => item.vendor === (widget.type === "radeon" ? "AMD" : "NVIDIA"))
    readonly property real value: metric.cpu ? (Cpu.sampled ? Cpu.percentage : -1)
        : metric.memory ? (Memory.total > 0 ? Memory.percentage : -1)
        : Number.isFinite(metric.gpu?.usage) ? metric.gpu.usage / 100 : -1

    ServiceUse { target: Cpu; active: widget.live && metric.cpu }
    ServiceUse { target: Memory; active: widget.live && metric.memory }
    ServiceUse { target: Gpu; active: widget.live && !metric.cpu && !metric.memory }

    CortetsuRingGauge {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: widget.px(70)
        Layout.preferredHeight: widget.px(70)
        value: metric.value
        label: ""
        pending: "—"
    }
    CortetsuText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: metric.memory && Memory.total > 0 ? qsTr("%1 / %2 GiB")
            .arg((Memory.used / 1048576).toFixed(1)).arg((Memory.total / 1048576).toFixed(1))
            : metric.gpu?.state === "suspended" ? qsTr("En reposo")
            : metric.gpu ? Gpu.model(metric.gpu)
            : metric.value < 0 ? qsTr("Sin lectura disponible") : ""
        elide: Text.ElideRight
    }
}
