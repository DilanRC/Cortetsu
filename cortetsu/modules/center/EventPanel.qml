pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../calendar/CalendarModel.js" as Model
import "CalendarGrid.js" as Grid

// The chosen event, and what it leads to: preparing it, a task, its link.
Flickable {
    id: root
    required property var center
    property var event: null
    property var today: new Date()
    // The first https of what it says: the call, the statement, the issue.
    readonly property string link: /https:\/\/[^\s<>")]+/.exec(`${event?.location ?? ""} ${event?.description ?? ""}`)?.[0] ?? ""
    readonly property var issue: /^https:\/\/github\.com\/([^/]+\/[^/]+)\/(issues|pull)\/(\d+)/.exec(link)
    readonly property bool ahead: !!event && Model.eventStart(event) > today

    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // Came for the time to prepare it, not for the event.
    property bool study: false
    onEventChanged: gaps.visible = root.study && !!event

    Column {
        id: column
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        CortetsuStateMessage { width: parent.width; visible: !root.event; icon: "event_busy"; title: qsTr("Ese evento ya no está"); detail: qsTr("Puede haberse borrado o movido fuera de este mes."); actionLabel: qsTr("Volver al calendario"); onActivated: root.center.go("calendar") }
        CortetsuText { width: parent.width; text: root.event ? root.event.title || qsTr("(Sin título)") : ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
        Column {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            visible: !!root.event
            CortetsuFact { width: parent.width; icon: "schedule"; label: root.event ? CortetsuRegional.formatDate(Model.eventStart(root.event), "longDay", true) : ""; value: !root.event ? "" : root.event.allDay ? qsTr("Todo el día") : `${Qt.formatTime(new Date(root.event.start), CortetsuRegional.clockPattern)} – ${Qt.formatTime(new Date(root.event.end), CortetsuRegional.clockPattern)}` }
            CortetsuFact { width: parent.width; icon: "calendar_month"; label: qsTr("Calendario"); value: root.event?.calendarName ?? "" }
            CortetsuFact { width: parent.width; visible: value.length > 0; icon: "location_on"; label: qsTr("Lugar"); value: root.event?.location ?? "" }
        }
        CortetsuText { width: parent.width; visible: text.length > 0; text: (root.event?.description ?? "").replace(/<[^>]*>/g, " ").slice(0, 600); textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: CortetsuDesign.colorOnSurfaceVariant }
        Column {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            visible: !!root.event
            CortetsuButton { width: parent.width; visible: !!root.issue && root.center.sectionOn("github"); active: true; icon: "code"; label: root.issue ? `${root.issue[1]} #${root.issue[3]}` : ""; onClicked: root.center.go({ section: "github", view: "item", repo: root.issue[1], number: Number(root.issue[3]), kind: root.issue[2] === "pull" ? "pr" : "issue" }) }
            CortetsuButton { width: parent.width; visible: root.link !== "" && !root.issue; active: true; icon: "link"; label: qsTr("Abrir el enlace"); tooltipText: root.link; onClicked: root.center.openUrl(root.link) }
            CortetsuButton { objectName: "eventStudy"; width: parent.width; visible: root.ahead; icon: "school"; label: qsTr("Reservar tiempo para prepararlo"); onClicked: gaps.visible = !gaps.visible }
            StudyBlock { id: gaps; width: parent.width; visible: false; center: root.center; title: root.event?.title ?? ""; due: root.event ? Model.eventStart(root.event).toISOString() : ""; link: root.event?.url ?? "" }
            CortetsuButton { width: parent.width; visible: root.center.sectionOn("tasks"); icon: "add_task"; label: qsTr("Crear una tarea"); onClicked: root.center.plan(["tasks", "add", "--title", root.event.title, "--due", Grid.iso(Model.eventStart(root.event))].concat(root.event.url ? ["--notes", root.event.url] : []), { label: qsTr("Crear la tarea"), icon: "add_task", section: "tasks", text: qsTr("Tarea creada") }) }
            CortetsuButton { width: parent.width; visible: !!root.event?.url; icon: "open_in_new"; label: qsTr("Abrir en Google Calendar"); onClicked: root.center.openUrl(root.event.url) }
            CortetsuButton { objectName: "eventDelete"; width: parent.width; visible: root.event?.writable === true; danger: true; icon: "delete"; label: qsTr("Borrar"); onClicked: root.center.plan(["calendar", "delete", root.event.id, "--calendar", root.event.calendarId], { label: qsTr("Borrar"), icon: "delete", danger: true, section: "calendar", text: qsTr("Evento borrado"), done: () => root.center.step(-1) }) }
        }
    }
}
