pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// Download and upload rates.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: network
    spacing: widget.px(CortetsuDesign.spacingCompact)
    property bool seen: false
    Connections {
        target: NetworkUsage
        function onDownloadSpeedChanged(): void { network.seen = true; }
        function onUploadSpeedChanged(): void { network.seen = true; }
    }
    ServiceUse { target: NetworkUsage; active: widget.live }

    function rate(value: real): string {
        const formatted = NetworkUsage.formatBytesRate(value);
        return qsTr("%1 %2/s").arg(formatted.value.toFixed(formatted.value < 10 ? 1 : 0)).arg(formatted.unit);
    }

    // Two fixed rows; each reads its rate, so samples do not
    // rebuild them.
    Repeater {
        model: 2
        delegate: RowLayout {
            id: rateRow
            required property int index
            readonly property var modelData: index === 0
                ? { icon: "south", label: qsTr("Descarga"), value: NetworkUsage.downloadSpeed }
                : { icon: "north", label: qsTr("Subida"), value: NetworkUsage.uploadSpeed }
            Layout.fillWidth: true
            spacing: widget.px(CortetsuDesign.spacingCompact)
            CortetsuIcon { text: rateRow.modelData.icon; iconSize: widget.px(CortetsuTypography.iconSmallPx); color: CortetsuDesign.colorPrimary }
            CortetsuText {
                Layout.fillWidth: true
                text: rateRow.modelData.label
                textSize: widget.px(CortetsuTypography.bodyPx)
                color: CortetsuDesign.colorOnSurfaceVariant
            }
            CortetsuText {
                text: network.seen ? network.rate(rateRow.modelData.value) : qsTr("Leyendo…")
                textSize: widget.px(CortetsuTypography.bodyLargePx)
                font.features: ({ "tnum": 1 })
            }
        }
    }
}
