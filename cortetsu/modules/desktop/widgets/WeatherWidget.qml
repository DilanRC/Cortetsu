pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../dashboard" as Dashboard
import "../DesktopLayout.js" as DesktopLayout
import "../../CortetsuTypography.js" as CortetsuTypography

// The weather service's last reading, or why there is none.
ColumnLayout {
    id: weather
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    spacing: 0

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: widget.px(CortetsuDesign.spacingStandard)

        CortetsuIcon {
            visible: !!Weather.cc
            text: Weather.icon
            iconSize: widget.px(CortetsuTypography.iconFeaturePx)
            color: CortetsuDesign.colorIndicator
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: widget.px(2)
            CortetsuText {
                Layout.fillWidth: true
                text: Weather.cc ? Weather.temp : qsTr("Sin pronóstico")
                textSize: widget.px(Weather.cc ? CortetsuTypography.displaySmallPx : CortetsuTypography.titleSmallPx)
                font.weight: Weather.cc ? Font.Light : Font.Medium
                elide: Text.ElideRight
            }
            CortetsuText {
                Layout.fillWidth: true
                text: Weather.cc ? Weather.description : qsTr("Elige una ubicación en Ajustes → Clima o espera a la primera consulta")
                textSize: widget.px(CortetsuTypography.bodyPx)
                color: CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            CortetsuText {
                Layout.fillWidth: true
                visible: !!Weather.cc && Weather.city.length > 0
                text: Weather.city
                textSize: widget.px(CortetsuTypography.labelMediumPx)
                color: CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    Dashboard.DashHourChart {
        Layout.fillWidth: true
        Layout.preferredHeight: weather.widget.px(DesktopLayout.hoursHeight - 8)
        visible: weather.widget.item?.hours === true && hours.length > 1
        hours: Weather.hourlyForecast.slice(0, 6)
    }
}
