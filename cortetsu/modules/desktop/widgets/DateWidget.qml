pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../calendar/CalendarModel.js" as CalendarModel

// The current month, today marked.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: month
    readonly property int year: Time.date.getFullYear()
    readonly property int monthIndex: Time.date.getMonth()
    readonly property int today: Time.date.getDate()
    readonly property var cells: CalendarModel.monthCells(year, monthIndex)
    spacing: widget.px(6)

    CortetsuText {
        Layout.fillWidth: true
        text: CortetsuRegional.formatDate(Time.date, "monthYear", true)
        textSize: widget.px(CortetsuTypography.titleSmallPx)
        font.family: CortetsuDesign.fontHeading
        font.weight: CortetsuDesign.headingWeight
        elide: Text.ElideRight
    }

    Grid {
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 7
        readonly property real cell: width / 7

        // Monday first, as the calendar surface.
        Repeater {
            model: 7
            delegate: CortetsuText {
                required property int index
                width: parent.cell
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((index + 1) % 7, Locale.NarrowFormat).toUpperCase()
                textSize: widget.px(CortetsuTypography.labelSmallPx)
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }

        Repeater {
            model: month.cells
            delegate: Item {
                id: day
                required property int modelData
                required property int index
                width: parent.cell
                height: widget.px(26)
                visible: modelData > 0 || index < 35

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height) - 2
                    height: width
                    radius: CortetsuDesign.radiusSmall
                    visible: day.modelData === month.today
                    color: CortetsuDesign.colorPrimary
                }

                CortetsuText {
                    anchors.centerIn: parent
                    visible: day.modelData > 0
                    text: day.modelData
                    textSize: widget.px(CortetsuTypography.labelMediumPx)
                    font.features: ({ "tnum": 1 })
                    color: day.modelData === month.today ? CortetsuDesign.colorOnPrimary : CortetsuDesign.colorOnSurface
                }
            }
        }
    }
}
