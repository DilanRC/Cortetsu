pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../components"
import "../../services"
import "../../utils"
import ".."
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// Network rate: the figure in ink, the direction as a label.
ColumnLayout {
    id: rate
    // null: it cannot be said.
    property var value
    property string label
    readonly property bool known: typeof value === "number"
    readonly property var f: NetworkUsage.formatBytesRate(known ? value : 0)
    spacing: 0
    RowLayout {
        spacing: CortetsuDesign.spacingUnit
        DashInk { text: rate.known ? rate.f.value.toFixed(1) : "—"; textSize: CortetsuTypography.inkTitlePx }
        CortetsuText { Layout.alignment: Qt.AlignBaseline; text: rate.known ? `${rate.f.unit}/s` : qsTr("Sin dato"); color: CortetsuDesign.colorOnSurfaceVariant; textSize: CortetsuTypography.bodySmallPx }
    }
    DashLabel { text: rate.label }
}
