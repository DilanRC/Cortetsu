pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../calendar"
import "../../settings/controls"
import "../../calendar/CalendarModel.js" as Model
import "../CalendarGrid.js" as Grid
import "../CenterText.js" as Words

// Google Calendar, laid out as its web: create and the month on the left, the
// week in the middle and the chosen event on the right. One reading covers the
// 42 days of the month sheet, so moving inside it asks for nothing.
CenterPage {
    id: root

    readonly property date today: clock.today
    readonly property var day: Grid.parse(ref.date, Model.dayStart(today))
    property string mode: "week"
    readonly property var days: Grid.days(mode, day)
    readonly property var events: listing.data?.events ?? []
    readonly property var event: view === "event" ? events.find(one => one.id === ref.id && one.calendarId === ref.calendarId) ?? null : null
    // The calendars give way to an open event before the week does.
    readonly property bool roomy: width >= (event ? 1100 : 840)

    creates: true
    onCreate: quick.focusField()
    client: listing
    list: mode === "agenda" ? agenda : null
    crumbs: event ? [{ label: event.title || qsTr("(Sin título)"), ref }] : []
    optionsComponent: Component { GoogleAccount { center: root.center } }

    function snapshot(): var { return { mode, y: grid.contentY }; }
    function restore(state: var): void { if (!state) return; root.mode = state.mode ?? "week"; grid.wantedY = state.y ?? -1; }
    function focusFirst(): void { mode === "agenda" ? agenda.forceActiveFocus() : grid.forceActiveFocus(); }
    // Moving in time stays in the same place of the history: ten weeks ahead is
    // one step back, not ten.
    function show(date: var): void { root.center.replace(Object.assign({}, { section: "calendar", date: Grid.iso(date) })); }
    function shift(delta: int): void { root.show(mode === "day" ? Model.addDays(day, delta) : mode === "week" ? Model.addDays(day, 7 * delta) : Model.addDays(day, 7 * delta)); }
    function openEvent(one: var): void { root.go({ section: "calendar", view: "event", id: one.id, calendarId: one.calendarId, date: Grid.iso(Model.eventStart(one)) }); }

    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier) return;
        event.accepted = true;
        if (event.key === Qt.Key_Left) root.shift(-1);
        else if (event.key === Qt.Key_Right) root.shift(1);
        else if (event.key === Qt.Key_T) root.show(root.today);
        else if (event.key === Qt.Key_D) root.mode = "day";
        else if (event.key === Qt.Key_W) root.mode = "week";
        else if (event.key === Qt.Key_A) root.mode = "agenda";
        else event.accepted = false;
    }

    // The day changes at midnight with the window open; a minute is enough.
    Timer { id: clock; property date today: new Date(); interval: 60000; repeat: true; running: root.visible; onTriggered: today = new Date() }
    CenterClient {
        id: listing
        center: root.center
        section: "calendar"
        args: ["calendar", "range", "--from", Grid.iso(Grid.sheetStart(root.day)), "--days", "42"]
        freshFor: 120
    }

    Flickable {
        id: side
        width: root.roomy ? 232 : 0
        visible: root.roomy
        height: parent.height
        contentHeight: sideColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: sideColumn
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            MiniMonth { width: parent.width; day: root.day; today: root.today; events: root.events; onChosen: date => root.show(date) }
            CenterHeading { width: parent.width; label: qsTr("Mis calendarios"); visible: calendars.count > 0 }
            Column {
                width: parent.width
                Repeater {
                    id: calendars
                    model: listing.data?.calendars ?? []
                    CenterRow {
                        required property var modelData
                        width: sideColumn.width
                        implicitHeight: 36
                        activeFocusOnTab: true
                        icon: modelData.selected ? "check_box" : "check_box_outline_blank"
                        iconColor: modelData.color || CortetsuDesign.colorOnSurfaceVariant
                        title: modelData.name
                        Accessible.role: Accessible.CheckBox
                        Accessible.checked: modelData.selected
                        Keys.onReturnPressed: clicked()
                        Keys.onSpacePressed: clicked()
                        // The same choice the calendar of the bar shows.
                        onClicked: { CalendarService.setCalendarEnabled(modelData.id, !modelData.selected); again.restart(); }
                    }
                }
            }
        }
    }
    Timer { id: again; interval: 700; onTriggered: { root.center.forget("calendar"); listing.reload(); } }

    Item {
        id: middle
        anchors { top: parent.top; bottom: parent.bottom; left: side.right; leftMargin: root.roomy ? CortetsuDesign.spacingSection : 0; right: panel.visible ? panel.left : parent.right; rightMargin: panel.visible ? CortetsuDesign.spacingSection : 0 }
        Column {
            id: bar
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            QuickAdd { id: quick; width: Math.min(640, parent.width); center: root.center; prefer: "event"; day: root.mode === "day" ? root.day : null }
            Item {
                width: parent.width
                height: 36
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: CortetsuDesign.spacingCompact
                    CortetsuButton { objectName: "calendarToday"; compact: true; label: qsTr("Hoy"); tooltipText: qsTr("Volver a hoy (T)"); onClicked: root.show(root.today) }
                    CortetsuButton { compact: true; icon: "chevron_left"; tooltipText: qsTr("Antes (←)"); onClicked: root.shift(-1) }
                    CortetsuButton { compact: true; icon: "chevron_right"; tooltipText: qsTr("Después (→)"); onClicked: root.shift(1) }
                    CortetsuText { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, modes.x - parent.x - x - CortetsuDesign.spacingStandard); elide: Text.ElideRight; text: Qt.locale().toString(root.day, root.mode === "day" ? "d 'de' MMMM yyyy" : "MMMM yyyy").replace(/^./, letter => letter.toUpperCase()); textSize: CortetsuTypography.titleMediumPx; font.weight: Font.DemiBold }
                }
                SettingSegmented {
                    id: modes
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    accessibleName: qsTr("Vista")
                    current: root.mode
                    options: [{ value: "day", label: qsTr("Día") }, { value: "week", label: qsTr("Semana") }, { value: "agenda", label: qsTr("Agenda") }]
                    onChosen: value => root.mode = value
                }
            }
        }
        CenterWaiting { center: root.center; client: listing }
        WeekGrid {
            id: grid
            anchors { top: bar.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
            visible: root.mode !== "agenda" && listing.ready
            days: root.days
            today: root.today
            events: root.events
            selectedId: root.event?.id ?? ""
            onOpened: one => root.openEvent(one)
        }
        CenterList {
            id: agenda
            anchors.fill: grid
            visible: root.mode === "agenda" && listing.ready
            center: root.center
            client: listing
            model: Grid.agenda(root.events, root.day, 14).reduce((all, entry) => all.concat(entry.events.map(one => ({ event: one, day: entry.day }))), [])
            emptyIcon: "event_available"
            emptyTitle: qsTr("Dos semanas libres")
            emptyAction: qsTr("Crear un evento")
            emptyActionIcon: "add"
            onEmptyActivated: quick.focusField()
            delegate: CenterRow {
                required property var modelData
                readonly property var one: modelData.event
                icon: "event"
                iconColor: one.color || CortetsuDesign.colorOnSurfaceVariant
                title: one.title || qsTr("(Sin título)")
                detail: [one.calendarName, one.location].filter(text => text).join(" · ")
                badge: one.allDay ? qsTr("Todo el día") : ""
                meta: CortetsuRegional.formatDate(modelData.day, "longDay", true) + (one.allDay ? "" : ` · ${Qt.formatTime(new Date(one.start), CortetsuRegional.clockPattern)}`)
                onClicked: root.openEvent(one)
            }
        }
    }
    EventPanel { id: panel; width: 300; anchors { top: parent.top; bottom: parent.bottom; right: parent.right } visible: root.view === "event" && listing.ready; center: root.center; event: root.event; study: root.ref.study === true; today: root.today }
}
