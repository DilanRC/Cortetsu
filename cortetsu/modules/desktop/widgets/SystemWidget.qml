pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// CPU, memory and GPU as one row of rings.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: system
    spacing: widget.px(CortetsuDesign.spacingCompact)
    // A sample has arrived since this view started: before that the
    // services hold 0, which is not a reading.
    property bool cpuSeen: false
    property bool memorySeen: Memory.total > 0
    Connections { target: Cpu; function onPercentageChanged(): void { system.cpuSeen = true; } }

    ServiceUse { target: Cpu; active: widget.live }
    ServiceUse { target: Memory; active: widget.live }
    ServiceUse { target: Gpu; active: widget.live }

    // One row per metric; the model is the count, so a new sample
    // updates the rows in place instead of rebuilding them.
    function metric(index: int): var {
        if (index === 0)
            return { label: qsTr("CPU"), seen: system.cpuSeen, value: Cpu.percentage, extra: Cpu.temperature > 0 ? qsTr("%1 °C").arg(Math.round(Cpu.temperature)) : "" };
        if (index === 1)
            return { label: qsTr("Memoria"), seen: system.memorySeen, value: Memory.percentage, extra: "" };
        return Gpu.type !== Gpu.noneType
            ? { label: qsTr("GPU"), seen: true, value: Gpu.percentage, extra: Gpu.temperature > 0 ? qsTr("%1 °C").arg(Math.round(Gpu.temperature)) : "" }
            : { label: qsTr("GPU"), seen: false, value: -1, extra: qsTr("En reposo") };
    }

    // 08-widgets: one ring per metric, its value inside, the
    // temperature (or why there is none) under it.
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: widget.px(CortetsuDesign.spacingCompact)
        Repeater {
            model: Gpu.type !== Gpu.noneType || Gpu.dgpuAsleep ? 3 : 2
            delegate: ColumnLayout {
                id: metric
                required property int index
                readonly property var modelData: system.metric(Gpu.type !== Gpu.noneType || Gpu.dgpuAsleep ? [0, 2, 1][index] : index)
                Layout.fillWidth: true
                spacing: widget.px(2)
                CortetsuRingGauge {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: widget.px(72)
                    Layout.preferredHeight: widget.px(72)
                    value: metric.modelData.seen ? metric.modelData.value : -1
                    label: metric.modelData.label
                    pending: metric.modelData.extra && !metric.modelData.seen ? "—" : "…"
                }
                CortetsuText {
                    Layout.alignment: Qt.AlignHCenter
                    text: metric.modelData.extra || " "
                    textSize: widget.px(CortetsuTypography.labelSmallPx)
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
            }
        }
    }
}
