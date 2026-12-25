pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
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

    // The last minute of both, on one scale.
    Shape {
        id: trace
        Layout.fillWidth: true
        Layout.fillHeight: true
        preferredRendererType: Shape.CurveRenderer
        readonly property real peak: Math.max(1024, ...NetworkUsage.downloadHistory, ...NetworkUsage.uploadHistory)
        function path(samples: var): var {
            const step = width / Math.max(1, NetworkUsage.historyLength - 1);
            return samples.map((value, i) => Qt.point(width - (samples.length - 1 - i) * step, height - 1 - value / peak * (height - 2)));
        }
        ShapePath {
            strokeWidth: 2
            strokeColor: CortetsuDesign.colorPrimary
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: trace.path(NetworkUsage.downloadHistory) }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Qt.alpha(CortetsuDesign.colorOnSurfaceVariant, 0.8)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: trace.path(NetworkUsage.uploadHistory) }
        }
    }
}
