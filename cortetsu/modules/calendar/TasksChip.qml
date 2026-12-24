import ".."
import "../../components"

// Google Tasks (INT-PROD-02) beside the calendar chips while it is on: the way
// to its lists in the Integrations Center, where it is signed in and turned off.
CortetsuButton {
    readonly property string status: CalendarService.tasksStatus
    compact: true
    icon: status === "scope_missing" ? "key" : "task_alt"
    label: status === "scope_missing" ? qsTr("Autorizar Google Tasks")
        : status === "api_error" ? qsTr("Activa la API de Tasks en tu proyecto de Google")
        : status === "error" ? qsTr("Google Tasks no respondió")
        : qsTr("Google Tasks")
    tooltipText: qsTr("Abrir en el Centro de Integraciones")
    onClicked: CortetsuShellState.openCenter("tasks")
}
