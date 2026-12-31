pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// The Calendar data for every screen: the event cache and calendar selection
// written by cortetsu-calendar, and the one sync process. Before, every
// Calendar view (two per screen) kept its own copy and its own sync, and Bottom
// Hub ran a third: opening the calendar started overlapping syncs.
// Google Calendar (INT-PROD-01) is opt-in: while it is off neither file is
// opened (nor the token, which only the helper reads) and nothing runs.
QtObject {
    id: root

    property var payload: ({})
    property var selection: ({})
    property string syncStatus: ""
    // Google has no session here, or it ended: signing in is in the Center.
    property bool signedOut: false
    readonly property bool syncing: calendarSync.running
    readonly property bool calendarEnabled: CortetsuConfig.integrationEnabled("INT-PROD-01")
    readonly property var events: (Array.isArray(payload.events) ? payload.events : []).filter(event => tasksEnabled || event?.kind !== "task")
    readonly property var calendars: Array.isArray(payload.calendars) ? payload.calendars : []
    // Google Tasks (INT-PROD-02), opt-in: dated tasks join the cache as
    // all-day entries ("kind":"task"). "scope_missing" means the stored
    // authorization predates the Tasks scope; authorizeTasks() asks again.
    readonly property string tasksId: "INT-PROD-02"
    // Tasks travel in the calendar's own sync: without it they are off too.
    readonly property bool tasksEnabled: CortetsuConfig.integrationEnabled(tasksId)
    readonly property string tasksStatus: typeof payload.tasksStatus === "string" ? payload.tasksStatus : "disabled"
    readonly property var enabledCalendars: Array.isArray(selection.enabled) ? selection.enabled : []
    // The calendar surface is open on some screen. Opening it requests a sync;
    // the helper reuses a cache younger than 15 minutes.
    readonly property bool open: CortetsuShellState.allStates().some(state => !!state?.cortetsuState?.calendar)

    readonly property string cachePath: `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/cortetsu/calendar-events.json`
    readonly property string selectionPath: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/cortetsu/calendar-selection.json`
    readonly property string helperPath: `${Quickshell.env("HOME")}/.local/bin/cortetsu-calendar`

    function parse(text: string): var {
        try {
            const value = JSON.parse(text);
            return value && typeof value === "object" ? value : {};
        } catch (_) {
            return {};
        }
    }

    function statusLabel(status: string): string {
        switch (status) {
        case "ok": return qsTr("Actualizado");
        case "cached": return qsTr("Sincronizado hace poco");
        case "partial": return qsTr("Sincronización parcial");
        case "auth_required": return qsTr("Hay que iniciar sesión");
        case "sync_in_progress": return qsTr("Ya se está sincronizando");
        default: return qsTr("No se pudo sincronizar");
        }
    }

    // A request that arrives during a sync (a toggle, a finished consent) runs
    // right after it instead of being dropped.
    property bool pendingSync: false
    property bool pendingForce: false

    function requestSync(force: bool): void {
        if (!calendarEnabled)
            return;
        if (calendarSync.running) {
            pendingSync = true;
            pendingForce = pendingForce || force;
            return;
        }
        syncStatus = qsTr("Sincronizando…");
        calendarSync.command = [helperPath, "sync", ...(tasksEnabled ? ["--tasks"] : []), ...(force ? ["--force"] : [])];
        calendarSync.running = true;
    }

    function setCalendarEnabled(calendarId: string, enabled: bool): void {
        if (!calendarEnabled || selectionProcess.running)
            return;
        selectionProcess.command = [helperPath, "set-selection", calendarId, enabled ? "true" : "false"];
        selectionProcess.running = true;
    }

    onOpenChanged: if (open) requestSync(false)
    // The first opening is what creates this.
    Component.onCompleted: if (open && !syncing) requestSync(false)
    // The cache records whether it holds tasks; the helper refetches on a change.
    onTasksEnabledChanged: if (open) requestSync(false)
    onCalendarEnabledChanged: {
        if (calendarEnabled) {
            if (open)
                requestSync(false);
            return;
        }
        pendingSync = false;
        pendingForce = false;
        calendarSync.running = false;
        payload = {};
        selection = {};
        syncStatus = "";
        signedOut = false;
    }

    property FileView cacheFile: FileView {
        path: root.calendarEnabled ? root.cachePath : ""
        watchChanges: true
        printErrors: false
        onLoaded: root.payload = root.parse(text())
        onLoadFailed: root.payload = ({})
        onFileChanged: reload()
    }

    property FileView selectionFile: FileView {
        path: root.calendarEnabled ? root.selectionPath : ""
        watchChanges: true
        printErrors: false
        onLoaded: root.selection = root.parse(text())
        onLoadFailed: root.selection = ({})
        onFileChanged: reload()
    }

    // startup inventory: cortetsu:calendar-sync
    property Process calendarSync: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.calendarEnabled)
                    return;
                const status = root.parse(text.trim()).status ?? "";
                root.syncStatus = root.statusLabel(status);
                root.signedOut = status === "auth_required";
            }
        }
        onExited: {
            if (!root.calendarEnabled)
                return;
            root.cacheFile.reload();
            if (root.pendingSync) {
                const force = root.pendingForce;
                root.pendingSync = false;
                root.pendingForce = false;
                Qt.callLater(() => root.requestSync(force));
            }
        }
    }

    property Process selectionProcess: Process {
        onExited: {
            root.selectionFile.reload();
            root.requestSync(true);
        }
    }
}
