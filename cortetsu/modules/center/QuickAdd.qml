pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../calendar/CalendarModel.js" as Model
import "CalendarGrid.js" as Grid

// "Entregar el informe mañana a las 5": says what it understood before anything
// is created, and creating still goes through the plan. The reading is local.
Column {
    id: root

    required property var center
    // "": what the sentence says; "event" or "task" when the section decides.
    property string prefer: ""
    property string chosen: ""
    // The day in view, for a sentence without one ("a las 5").
    property var day: null
    property string listId: ""
    readonly property var parsed: parser.data
    readonly property string kind: chosen || prefer || parsed?.kind || "event"
    readonly property bool taskReady: root.center.sectionOn("tasks")
    readonly property string date: parsed?.date ?? (day ? Grid.iso(day) : "")
    readonly property bool complete: !!parsed && parsed.title.length > 0 && (kind === "task" || date !== "")

    readonly property bool writing: field.activeFocus
    function focusField(): void { field.forceActiveFocus(); field.selectAll(); }
    function create(): void {
        if (!root.complete) return;
        const done = () => { field.clear(); root.chosen = ""; };
        if (root.kind === "task")
            return root.center.plan(["tasks", "add", "--title", root.parsed.title].concat(root.date && (root.parsed.date || !root.day) ? ["--due", root.date] : [], root.listId ? ["--list", root.listId] : []),
                { label: qsTr("Crear la tarea"), icon: "add_task", section: "tasks", text: qsTr("Tarea creada"), done });
        const when = root.parsed.time ? ["--start", `${root.date}T${root.parsed.time}`, "--end", root.end()] : ["--date", root.date];
        root.center.plan(["calendar", "create", "--title", root.parsed.title].concat(when), { label: qsTr("Crear el evento"), icon: "event", section: "calendar", text: qsTr("Evento creado"), done });
    }
    // The sentence's own end when it has a date; otherwise the same length on the day in view.
    function end(): string {
        if (root.parsed.end) return root.parsed.end;
        const start = Model.parseDate(root.date);
        const [hour, minute] = root.parsed.time.split(":").map(Number);
        const [endHour, endMinute] = (root.parsed.endTime ?? `${hour + 1}:${minute}`).split(":").map(Number);
        const crosses = endHour * 60 + endMinute <= hour * 60 + minute;
        const at = new Date(start.getFullYear(), start.getMonth(), start.getDate() + (crosses ? 1 : 0), endHour, endMinute);
        const two = value => String(value).padStart(2, "0");
        return `${Grid.iso(at)}T${two(at.getHours())}:${two(at.getMinutes())}`;
    }
    function summary(): string {
        if (!root.parsed) return "";
        if (root.kind === "event" && !root.date) return qsTr("¿Qué día? Añade «mañana», «el viernes» o una fecha.");
        const day = root.date ? CortetsuRegional.formatDate(Model.parseDate(root.date), "longDay", true) : qsTr("Sin fecha");
        if (root.kind === "task") return qsTr("Tarea · %1").arg(root.parsed.date || !root.day ? day : qsTr("Sin fecha"));
        return root.parsed.time ? qsTr("Evento · %1 · %2").arg(day).arg([root.parsed.time, root.parsed.endTime].filter(time => time).join(" – ")) : qsTr("Evento · %1 · todo el día").arg(day);
    }

    spacing: CortetsuDesign.spacingCompact

    Timer { id: wait; interval: 250; onTriggered: parser.args = field.text.trim() ? ["calendar", "parse", field.text.trim()] : [] }
    CenterClient { id: parser; center: root.center; freshFor: 3600 }

    CortetsuSearchBar {
        id: field
        objectName: "quickAdd"
        glyph: "add"
        width: parent.width
        compact: true
        placeholderText: root.prefer === "task" ? qsTr("Añadir: «Entregar informe el viernes»") : qsTr("Añadir: «Tutoría mañana a las 10»")
        Accessible.name: qsTr("Entrada rápida")
        onTextEdited: wait.restart()
        onTextChanged: if (text === "") parser.args = []
        onAccepted: { if (wait.running) { wait.stop(); wait.triggered(); } else root.create(); }
        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && text.length > 0
        Keys.onEscapePressed: event => { if (text.length > 0) clear(); else event.accepted = false; }
    }
    Row {
        id: understood
        visible: field.text.trim().length > 0 && !!root.parsed
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        CortetsuIcon { id: mark; anchors.verticalCenter: parent.verticalCenter; text: root.kind === "task" ? "task_alt" : "event"; iconSize: CortetsuTypography.iconSmallPx; color: root.complete ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorWarning }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - mark.width - swap.width - add.width - 3 * parent.spacing
            CortetsuText { width: parent.width; text: root.parsed?.title ?? ""; textFormat: Text.PlainText; elide: Text.ElideRight }
            CortetsuText { objectName: "quickSummary"; width: parent.width; text: root.summary(); textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant; wrapMode: Text.WordWrap }
        }
        CortetsuButton { id: swap; anchors.verticalCenter: parent.verticalCenter; compact: true; visible: root.prefer === "" && root.taskReady; width: visible ? implicitWidth : 0; icon: "swap_horiz"; tooltipText: root.kind === "task" ? qsTr("Mejor un evento") : qsTr("Mejor una tarea"); onClicked: root.chosen = root.kind === "task" ? "event" : "task" }
        CortetsuButton { id: add; objectName: "quickCreate"; anchors.verticalCenter: parent.verticalCenter; compact: true; active: true; disabled: !root.complete; icon: "add"; tooltipText: qsTr("Crear (Intro)"); onClicked: root.create() }
    }
}
