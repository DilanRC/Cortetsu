pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../calendar" as Calendar
import "../../calendar/CalendarModel.js" as CalendarModel
import "../../CortetsuTypography.js" as CortetsuTypography

// What comes next in Google Calendar, from the cache every calendar view
// reads. A task that is overdue stays out: this looks ahead.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: agenda
    readonly property var next: CalendarModel.upcoming(Calendar.CalendarService.events, Time.date, 4)
    // The helper answers from its cache when that is younger than 15 minutes.
    readonly property bool syncing: widget.live && !widget.editing
    onSyncingChanged: if (syncing) Calendar.CalendarService.requestSync(false)
    Component.onCompleted: if (syncing) Calendar.CalendarService.requestSync(false)

    spacing: widget.px(CortetsuDesign.spacingCompact)

    function when(event: var): string {
        const start = CalendarModel.eventStart(event);
        const day = CalendarModel.sameDay(start, Time.date) || start < Time.date ? qsTr("Hoy")
            : CalendarModel.sameDay(start, CalendarModel.addDays(Time.date, 1)) ? qsTr("Mañana")
            : CortetsuRegional.formatDate(start, "weekdayDay", true);
        return event.allDay ? day : start < Time.date ? qsTr("Ahora")
            : `${day}, ${Qt.formatDateTime(start, CortetsuRegional.clockPattern)}`;
    }

    Timer {
        interval: 15 * 60000
        repeat: true
        running: agenda.syncing
        onTriggered: Calendar.CalendarService.requestSync(false)
    }

    Repeater {
        model: agenda.next
        delegate: RowLayout {
            id: entry
            required property var modelData
            Layout.fillWidth: true
            spacing: agenda.widget.px(CortetsuDesign.spacingCompact)
            CortetsuIcon {
                text: entry.modelData.kind === "task" ? "task_alt" : "event"
                iconSize: agenda.widget.px(CortetsuTypography.iconSmallPx)
                color: CortetsuDesign.colorPrimary
            }
            CortetsuText {
                Layout.fillWidth: true
                text: entry.modelData.title || qsTr("Sin título")
                textSize: agenda.widget.px(CortetsuTypography.bodyPx)
                elide: Text.ElideRight
            }
            CortetsuText {
                text: agenda.when(entry.modelData)
                textSize: agenda.widget.px(CortetsuTypography.labelMediumPx)
                color: CortetsuDesign.colorOnSurfaceVariant
                font.features: ({ "tnum": 1 })
            }
        }
    }
    CortetsuText {
        Layout.fillWidth: true
        visible: agenda.next.length === 0
        text: Calendar.CalendarService.signedOut ? qsTr("Inicia sesión en Centro → Google Calendar para ver tu agenda")
            : qsTr("Nada en los próximos días")
        textSize: agenda.widget.px(CortetsuTypography.bodyPx)
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
    }
    Item { Layout.fillHeight: true }
}
