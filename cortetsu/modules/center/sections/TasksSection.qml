pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../calendar/CalendarModel.js" as Model
import "../CalendarGrid.js" as Grid

// Google Tasks, laid out as its board: a column for each list. The circle
// completes a task (and undoes it); the task itself opens on the right.
CenterPage {
    id: root

    readonly property var lists: listing.data?.lists ?? []
    readonly property var task: view === "task" ? lists.reduce((found, one) => found ?? one.tasks.find(task => task.id === ref.id), null) ?? null : null
    readonly property string today: Grid.iso(new Date())
    onTaskChanged: study.visible = root.ref.study === true && !!task
    property bool showDone: false

    creates: true
    onCreate: quick.focusField()
    client: listing
    list: null
    crumbs: task ? [{ label: task.title, ref }] : []
    optionsComponent: Component { GoogleAccount { center: root.center } }
    function snapshot(): var { return { showDone, x: board.contentX }; }
    function restore(state: var): void { if (!state) return; root.showDone = state.showDone === true; board.wantedX = state.x ?? 0; }
    function focusFirst(): void { (columns.count > 0 ? columns.itemAt(0).rows : root).forceActiveFocus(); }
    // The columns come with the answer; the keyboard goes to the first then.
    readonly property bool built: columns.count > 0
    // Whoever is already writing keeps it.
    onBuiltChanged: if (built && root.activeFocus && !quick.writing) Qt.callLater(root.focusFirst)

    // Completing is the one write of every day, and it is undone with one press:
    // it still goes through the plan, which names the task and the account.
    function toggle(task: var): void {
        root.center.plan(["tasks", task.done ? "undone" : "done", task.id, "--list", task.listId], { label: task.done ? qsTr("Reabrir") : qsTr("Completar"), icon: task.done ? "undo" : "check", section: "tasks", text: task.done ? qsTr("Tarea reabierta") : qsTr("Tarea completada") });
    }
    function dueText(task: var): string {
        if (!task.due) return "";
        if (task.due === root.today) return qsTr("Hoy");
        return CortetsuRegional.formatDate(Model.parseDate(task.due), "weekdayDay", true) + (task.due < root.today && !task.done ? qsTr(" · vencida") : "");
    }
    onListsChanged: root.center.report("tasks", listing.error?.code ?? "", lists.reduce((sum, one) => sum + one.tasks.filter(task => !task.done && task.due && task.due <= today).length, 0))

    CenterClient { id: listing; center: root.center; section: "tasks"; args: ["tasks", "lists"]; freshFor: 60 }
    property var kept: null
    // A change makes the columns anew: the keyboard goes back to where it was.
    Connections {
        target: listing
        function onReplacing(): void {
            root.kept = null;
            for (let i = 0; i < columns.count; i++) {
                const { rows, modelData } = columns.itemAt(i);
                if (rows.activeFocus) root.kept = { list: modelData.id, row: { index: rows.currentIndex, y: rows.contentY } };
            }
        }
        function onReplaced(): void {
            for (let i = 0; root.kept && i < columns.count; i++) {
                const { rows, modelData } = columns.itemAt(i);
                if (modelData.id !== root.kept.list) continue;
                rows.restore(root.kept.row);
                rows.forceActiveFocus();
            }
        }
    }

    Item {
        id: top
        width: parent.width
        height: Math.max(quick.implicitHeight, 38)
        QuickAdd { id: quick; width: Math.min(640, parent.width - done.width - 24); center: root.center; prefer: "task" }
        CortetsuButton { id: done; anchors.right: parent.right; pill: true; active: root.showDone; icon: "check_circle"; label: qsTr("Ver completadas"); onClicked: root.showDone = !root.showDone }
    }
    CenterWaiting { center: root.center; client: listing }
    Flickable {
        id: board
        property real wantedX: 0
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingComfortable; bottom: parent.bottom; left: parent.left; right: panel.visible ? panel.left : parent.right; rightMargin: panel.visible ? CortetsuDesign.spacingSection : 0 }
        contentWidth: Math.max(width, columns.count * (columnWidth + 16))
        readonly property real columnWidth: Math.max(280, Math.min(420, (width - (columns.count - 1) * 16) / Math.max(1, columns.count)))
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onContentWidthChanged: if (wantedX > 0) { contentX = Math.min(wantedX, Math.max(0, contentWidth - width)); wantedX = 0; }
        Row {
            spacing: 16
            Repeater {
                id: columns
                model: root.lists
                CortetsuInkWell {
                    id: column
                    required property var modelData
                    property alias rows: rows
                    readonly property var shown: modelData.tasks.filter(task => root.showDone || !task.done)
                    width: board.columnWidth
                    height: board.height
                    CenterHeading { id: title; x: 16; y: 14; width: parent.width - 32; label: column.modelData.title; count: column.shown.length }
                    CenterList {
                        id: rows
                        anchors { top: title.bottom; topMargin: 10; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 8 }
                        center: root.center
                        model: column.shown
                        emptyIcon: "task_alt"
                        emptyTitle: qsTr("Nada pendiente")
                        emptyAction: qsTr("Añadir una tarea")
                        emptyActionIcon: "add"
                        onEmptyActivated: { quick.listId = column.modelData.id; quick.focusField(); }
                        // Space completes, as the circle does.
                        Keys.onSpacePressed: if (currentItem) root.toggle(currentItem.modelData)
                        delegate: CenterRow {
                            required property var modelData
                            icon: modelData.done ? "check_circle" : "radio_button_unchecked"
                            iconColor: modelData.done ? CortetsuDesign.colorSuccess : CortetsuDesign.colorOnSurfaceVariant
                            iconAction: modelData.done ? qsTr("Reabrir %1").arg(modelData.title) : qsTr("Completar %1").arg(modelData.title)
                            title: modelData.title
                            strike: modelData.done
                            selected: root.task?.id === modelData.id
                            detail: root.dueText(modelData)
                            onIconClicked: root.toggle(modelData)
                            onClicked: root.go({ section: "tasks", view: "task", id: modelData.id, listId: modelData.listId })
                        }
                    }
                }
            }
        }
    }
    Flickable {
        id: panel
        visible: root.view === "task" && listing.ready
        width: 300
        anchors { top: board.top; bottom: parent.bottom; right: parent.right }
        contentHeight: details.implicitHeight
        clip: true
        readonly property var issue: /^https:\/\/github\.com\/([^/]+\/[^/]+)\/(issues|pull)\/(\d+)/.exec(root.task?.link ?? "")
        Column {
            id: details
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuStateMessage { width: parent.width; visible: !root.task; icon: "task_alt"; title: qsTr("Esa tarea ya no está"); actionLabel: qsTr("Volver a las listas"); onActivated: root.go("tasks") }
            CortetsuText { width: parent.width; text: root.task?.title ?? ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
            CortetsuText { width: parent.width; visible: text.length > 0; text: root.task ? root.dueText(root.task) : ""; color: CortetsuDesign.colorOnSurfaceVariant }
            CortetsuText { width: parent.width; visible: text.length > 0; text: root.task?.notes ?? ""; textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: CortetsuDesign.colorOnSurfaceVariant }
            CortetsuButton { width: parent.width; visible: !!root.task; active: true; icon: root.task?.done ? "undo" : "check"; label: root.task?.done ? qsTr("Reabrir") : qsTr("Completar"); onClicked: root.toggle(root.task) }
            CortetsuButton { objectName: "taskStudy"; width: parent.width; visible: !!root.task?.due && !root.task.done && root.task.due >= root.today; icon: "school"; label: qsTr("Reservar tiempo"); onClicked: study.visible = !study.visible }
            StudyBlock { id: study; width: parent.width; visible: false; center: root.center; title: root.task?.title ?? ""; due: root.task?.due ?? ""; link: root.task?.link ?? "" }
            CortetsuButton { width: parent.width; visible: !!panel.issue && root.center.sectionOn("github"); icon: "code"; label: panel.issue ? `${panel.issue[1]} #${panel.issue[3]}` : ""; onClicked: root.go({ section: "github", view: "item", repo: panel.issue[1], number: Number(panel.issue[3]), kind: panel.issue[2] === "pull" ? "pr" : "issue" }) }
            CortetsuButton { width: parent.width; visible: !!root.task?.link && !panel.issue; icon: "link"; label: qsTr("Abrir el enlace"); onClicked: root.center.openUrl(root.task.link) }
            CortetsuButton { width: parent.width; visible: !!root.task?.due && root.center.sectionOn("calendar"); icon: "calendar_month"; label: qsTr("Ver ese día"); onClicked: root.go({ section: "calendar", date: root.task.due }) }
            CortetsuButton { width: parent.width; visible: !!root.task; danger: true; icon: "delete"; label: qsTr("Borrar"); onClicked: root.center.plan(["tasks", "delete", root.task.id, "--list", root.task.listId], { label: qsTr("Borrar"), icon: "delete", danger: true, section: "tasks", text: qsTr("Tarea borrada"), done: () => root.center.step(-1) }) }
        }
    }
}
