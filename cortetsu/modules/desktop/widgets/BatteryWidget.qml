pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// Charge, state and time left, from UPower.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: battery
    spacing: widget.px(CortetsuDesign.spacingCompact)

    function duration(seconds: int): string {
        const hours = Math.floor(seconds / 3600);
        const minutes = Math.round((seconds % 3600) / 60);
        return hours > 0 ? qsTr("%1 h %2 min").arg(hours).arg(minutes) : qsTr("%1 min").arg(minutes);
    }

    RowLayout {
        Layout.fillWidth: true
        CortetsuIcon {
            text: CortetsuPower.charging ? "battery_charging_full" : CortetsuPower.critical ? "battery_alert" : "battery_full"
            iconSize: widget.px(CortetsuTypography.iconMediumPx)
            color: CortetsuPower.critical ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary
        }
        CortetsuText {
            Layout.fillWidth: true
            text: CortetsuPower.hasBattery ? qsTr("%1 %").arg(CortetsuPower.percent) : qsTr("No disponible")
            textSize: widget.px(CortetsuPower.hasBattery ? CortetsuTypography.displaySmallPx : CortetsuTypography.titleSmallPx)
            font.weight: Font.Light
            font.features: ({ "tnum": 1 })
        }
    }
    CortetsuProgressBar {
        Layout.fillWidth: true
        visible: CortetsuPower.hasBattery
        value: CortetsuPower.percent / 100
        fillColor: CortetsuPower.critical ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary
    }
    CortetsuText {
        Layout.fillWidth: true
        text: !CortetsuPower.hasBattery ? qsTr("UPower no informa de la batería")
            : CortetsuPower.charging ? (CortetsuPower.timeToFull > 0 ? qsTr("Cargando · llena en %1").arg(battery.duration(CortetsuPower.timeToFull)) : qsTr("Cargando"))
            : CortetsuPower.onBattery ? (CortetsuPower.timeToEmpty > 0 ? qsTr("Quedan %1").arg(battery.duration(CortetsuPower.timeToEmpty)) : qsTr("Con batería"))
            : qsTr("Conectado, sin cargar")
        textSize: widget.px(CortetsuTypography.bodySmallPx)
        color: CortetsuDesign.colorOnSurfaceVariant
        elide: Text.ElideRight
    }
}
