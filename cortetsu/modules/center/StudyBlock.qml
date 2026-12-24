pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../settings/controls"

// From something due to the time to do it: free gaps of the real calendar
// before the date, one press each. The plan is shown before it is created.
Column {
    id: root

    required property var center
    property string title: ""
    property string due: ""
    property string link: ""
    property int minutes: 60

    function reserve(slot: var): void {
        root.center.plan(["calendar", "create", "--title", qsTr("Estudiar: %1").arg(root.title), "--start", slot.start, "--end", slot.end].concat(root.link ? ["--description", root.link] : []),
            { label: qsTr("Reservar"), icon: "event_available", section: "calendar", text: qsTr("Bloque reservado"), done: () => slots.reload() });
    }

    spacing: CortetsuDesign.spacingUnit
    CenterClient { id: slots; center: root.center; section: "calendar"; active: root.visible && root.due !== ""; freshFor: 20
        args: root.due ? ["calendar", "slots", "--before", root.due.length === 10 ? `${root.due}T23:59` : root.due, "--minutes", String(root.minutes)] : [] }

    SettingSegmented {
        width: parent.width
        accessibleName: qsTr("Duración del bloque")
        current: root.minutes
        options: [{ value: 30, label: "30 min" }, { value: 60, label: "1 h" }, { value: 120, label: "2 h" }]
        onChosen: value => root.minutes = value
    }
    CortetsuText {
        width: parent.width
        visible: text.length > 0
        text: slots.loading && !slots.ready ? qsTr("Buscando huecos libres…") : slots.error && !slots.ready ? slots.error.message : slots.ready && slots.data.slots.length === 0 ? qsTr("No queda un hueco así antes de la fecha. Prueba uno más corto.") : ""
        textSize: CortetsuTypography.labelMediumPx
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
    }
    Repeater {
        model: slots.data?.slots ?? []
        CenterRow {
            required property var modelData
            required property int index
            readonly property date from: new Date(modelData.start)
            objectName: `studySlot${index}`
            width: root.width
            activeFocusOnTab: true
            icon: "event_available"
            title: CortetsuRegional.formatDate(from, "longDay", true)
            detail: `${Qt.formatTime(from, CortetsuRegional.clockPattern)} – ${Qt.formatTime(new Date(modelData.end), CortetsuRegional.clockPattern)}`
            Keys.onReturnPressed: clicked()
            onClicked: root.reserve(modelData)
        }
    }
}
