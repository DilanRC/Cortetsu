pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// The primary disk: how full and how much is free.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: storage
    spacing: widget.px(CortetsuDesign.spacingCompact)
    readonly property var disk: Storage.primaryDisk
    ServiceUse { target: Storage; active: widget.live }

    RowLayout {
        Layout.fillWidth: true
        CortetsuIcon { text: "hard_drive"; iconSize: widget.px(CortetsuTypography.iconSmallPx); color: CortetsuDesign.colorPrimary }
        CortetsuText {
            Layout.fillWidth: true
            text: storage.disk ? storage.disk.mount : qsTr("Almacenamiento")
            textSize: widget.px(CortetsuTypography.bodyPx)
            font.weight: Font.DemiBold
            elide: Text.ElideMiddle
        }
        CortetsuText {
            visible: !!storage.disk
            text: storage.disk ? `${Math.round(storage.disk.perc * 100)} %` : ""
            textSize: widget.px(CortetsuTypography.bodyPx)
            font.features: ({ "tnum": 1 })
        }
    }
    CortetsuProgressBar {
        Layout.fillWidth: true
        value: storage.disk ? storage.disk.perc : -1
        fillColor: (storage.disk?.perc ?? 0) > 0.9 ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary
    }
    CortetsuText {
        Layout.fillWidth: true
        text: {
            const disk = storage.disk;
            if (!disk)
                return qsTr("Leyendo…");
            const free = NetworkUsage.formatBytes(disk.free * 1024);
            return qsTr("%1 %2 libres").arg(free.value.toFixed(1)).arg(free.unit);
        }
        textSize: widget.px(CortetsuTypography.bodySmallPx)
        color: (storage.disk?.perc ?? 0) > 0.9 ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
    }
}
