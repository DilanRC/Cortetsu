pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// Google Tasks (INT-PROD-02) beside the calendar chips: turns the opt-in on
// and off, and asks for the Tasks permission when the stored authorization
// predates it. While off, the calendar helper makes no Tasks request.
Rectangle {
    id: chip

    readonly property bool enabledTasks: CalendarService.tasksEnabled
    readonly property bool needsAuth: enabledTasks && CalendarService.tasksStatus === "scope_missing"
    readonly property bool failed: enabledTasks && (CalendarService.tasksStatus === "error" || CalendarService.tasksStatus === "api_error")
    readonly property string label: CalendarService.tasksAuthorizing ? qsTr("Esperando al navegador…")
        : needsAuth ? qsTr("Autorizar Google Tasks")
        : failed && CalendarService.tasksStatus === "api_error" ? qsTr("Activa la API de Tasks en tu proyecto de Google")
        : failed ? qsTr("Google Tasks no respondió")
        : qsTr("Google Tasks")

    function activate(): void {
        if (CalendarService.tasksAuthorizing)
            return;
        if (needsAuth)
            CalendarService.authorizeTasks();
        else
            CalendarService.setTasksEnabled(!enabledTasks);
    }

    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: CortetsuDesign.colorIndicator
    Keys.onSpacePressed: activate()
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Accessible.role: needsAuth ? Accessible.Button : Accessible.CheckBox
    Accessible.name: label
    Accessible.checkable: !needsAuth
    Accessible.checked: enabledTasks
    Accessible.onToggleAction: activate()
    Accessible.onPressAction: activate()
    implicitWidth: row.implicitWidth + CortetsuDesign.spacingStandard * 2
    // controlHeight, not the 30 px of the calendar chips: qml-design-lint
    // requires a 36 px target for new controls (Content.qml predates it).
    implicitHeight: CortetsuDesign.controlHeight
    radius: height / 2
    color: needsAuth || failed ? Qt.alpha(CortetsuDesign.colorWarning, 0.16)
        : enabledTasks ? CortetsuDesign.colorSecondaryContainer : Qt.alpha(CortetsuDesign.colorWashi, 0.06)
    readonly property color ink: needsAuth || failed ? CortetsuDesign.colorWarning
        : enabledTasks ? CortetsuDesign.colorOnSecondaryContainer : CortetsuDesign.colorOnSurfaceVariant

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: CortetsuDesign.spacingCompact
        CortetsuIcon { text: chip.needsAuth ? "key" : "task_alt"; color: chip.ink; iconSize: CortetsuTypography.labelMediumPx }
        CortetsuText { text: chip.label; color: chip.ink; textSize: CortetsuTypography.labelMediumPx }
        CortetsuText { visible: !chip.needsAuth && !CalendarService.tasksAuthorizing; text: chip.enabledTasks ? "✓" : "+"; color: chip.ink; textSize: CortetsuTypography.labelMediumPx }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chip.activate() }
}
