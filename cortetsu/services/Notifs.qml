pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../modules"
import "../modules/CortetsuNotificationModel.js" as HistoryModel

Singleton {
    id: root
    property var list: []
    // One clock for every notification's relative time ("5 min"): a timer per
    // NotifData meant one wakeup per notification, history included.
    readonly property Timer timeStrClock: Timer {
        running: root.list.length > 0
        repeat: true
        interval: 30000
        onTriggered: root.list.forEach(item => item && !item.closed && item.updateTimeStr())
    }
    // The history the owner and the model accept (2048 entries): one more
    // and every save fails with INVALID_HISTORY while the list keeps growing.
    // The oldest are closed past it. The variable only lowers it, for tests.
    readonly property int historyLimit: Math.max(1, Math.min(2048, Number(Quickshell.env("CORTETSU_NOTIFICATION_HISTORY_LIMIT")) || 2048))
    property int revision: 0
    property bool dnd: false
    property bool dndLoaded: false
    property bool dndStorageReady: false
    property var clearState: null
    property bool clearStorageReady: false
    property bool historyAwaitingClear: false
    property bool snapshotPending: false
    property bool snapshotInFlight: false
    // The save on its way to the owner: {items, ids, removed}.
    property var snapshotBatch: null
    property string snapshotPayload: ""
    property string snapshotReadback: ""
    property string lastWriteError: ""
    // The owner did not confirm the last save; it is sent again until it does.
    property bool saveFailed: false
    property bool loaded: false
    // The ids the file held at the last confirmed save or read. A file edit
    // closes only these. This and the two sets below change in place: nothing
    // binds to them.
    property var savedIds: new Set()
    // What the next save carries: notifications that arrived or changed, and
    // the ids of the closed ones. A save costs what changed, not the history.
    property var unsaved: new Set()
    property var unsavedRemovals: new Set()
    // MD5 of the file text whose ids are exactly savedIds; empty when unknown.
    // The owner answers every save with it, so our own write is recognised
    // without parsing up to 2048 entries again.
    property string syncedDigest: ""
    property bool externalPending: false
    // The popups on screen, newest first, kept apart so that drawing them
    // never walks the history.
    property var popupItems: []
    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu`

    onDndChanged: {
        if (dndLoaded && CortetsuConfig.toastDndChanged)
            CortetsuToaster.toast(qsTr("No molestar"), dnd ? qsTr("Activado") : qsTr("Desactivado"), "notifications_paused");
    }

    // Every screen that shows popups has a fullscreen window. With one left
    // free the notification pops up there; each screen decides what it draws
    // (NotificationModel.popupsOn).
    function fullscreenEverywhere(): bool {
        const screens = Quickshell.screens.filter(screen => CortetsuConfig.forScreen(screen, "notifications.popups") !== false);
        return screens.length > 0 && screens.every(screen => CortetsuHypr.fullscreenOn(screen));
    }
    function shouldShowPopup(): bool {
        return dndLoaded && dndStorageReady && !dnd && !CortetsuShellState.anySidebarOpen() && !(CortetsuConfig.suppressNotificationsInFullscreen && fullscreenEverywhere());
    }
    function pruneHistory(): void {
        if (list.length > historyLimit)
            notClosed().slice(historyLimit).forEach(old => old.close());
    }
    function admit(item: var): void {
        list = [item, ...list];
        notePopup(item);
        noteChanged(item);
        pruneHistory();
    }
    function scheduleSave(): void {
        if (loaded) saveTimer.restart();
    }
    function noteChanged(item: var): void {
        revision += 1;
        if (item.closed) return;
        unsaved.add(item);
        scheduleSave();
    }
    function notePopup(item: var): void {
        const others = popupItems.filter(other => other !== item);
        if (item.popup) {
            const older = others.findIndex(other => other.time <= item.time);
            others.splice(older < 0 ? others.length : older, 0, item);
        }
        popupItems = others;
        revision += 1;
    }
    function noteClosed(item: NotifData): void {
        unsaved.delete(item);
        if (savedIds.has(item.key) || snapshotBatch?.ids.has(item.key)) {
            unsavedRemovals.add(item.key);
            scheduleSave();
        }
        revision += 1;
    }
    function notClosed(): var {
        root.revision;
        return root.list.filter(item => !item.closed);
    }
    function popups(): var {
        return root.popupItems;
    }
    function remove(item: NotifData): void {
        list = list.filter(entry => entry !== item);
        revision += 1;
        item.destroy();
    }
    function clear(): void {
        Quickshell.execDetached(["cortetsu-notifications", "clear"]);
    }
    function applyClearState(next: var): void {
        const observed = HistoryModel.observeClear(clearState, next);
        clearStorageReady = observed !== null;
        if (observed === null) { lastWriteError = "INVALID_CLEAR_STATE"; return; }
        clearState = observed.state;
        if (observed.clear) {
            savedIds.clear();
            syncedDigest = "";
            list.slice().forEach(item => item.close());
        }
        // A pending marker was durably written before []. Until the owner
        // completes that clear, the old disk array must not restore entries.
        if (historyAwaitingClear && !observed.moved) { consumeHistory(); return; }
        // The text in hand no longer serves; the load below asks for the marker again.
        historyAwaitingClear = false;
        if (history) history.reload();
    }
    function consumeHistory(): void {
        if (clearState === null) return;
        historyAwaitingClear = false;
        if (loaded) applyExternalEdit();
        else restoreSnapshot();
    }
    function entryOf(item: NotifData): var {
        return {
            id: item.key, time: item.time.getTime(), summary: item.summary, body: item.body,
            appIcon: item.appIcon, appName: item.appName, image: item.image,
            expireTimeout: item.expireTimeout, urgency: item.urgency, resident: item.resident,
            hasActionIcons: item.hasActionIcons
        };
    }
    function saveSnapshot(): void {
        if (snapshotInFlight) { snapshotPending = true; return; }
        if (clearState === null) { lastWriteError = "CLEAR_STATE_UNAVAILABLE"; return; }
        const items = Array.from(unsaved).sort((a, b) => b.time - a.time);
        const next = HistoryModel.patchRequest(items.map(entryOf), unsavedRemovals, savedIds, clearState.revision, {
            total: Math.min(historyLimit, CortetsuConfig.notificationHistoryLimit || historyLimit),
            app: CortetsuConfig.notificationHistoryAppLimit
        });
        if (next === null) { lastWriteError = "INVALID_HISTORY"; return; }
        const sent = items.slice(items.length - next.sent);
        snapshotBatch = {items: sent, removed: next.request.removed,
            ids: new Set(next.request.added.concat(next.request.changed).map(entry => entry.id))};
        sent.forEach(item => unsaved.delete(item));
        next.request.removed.forEach(id => unsavedRemovals.delete(id));
        snapshotPending = unsaved.size > 0 || unsavedRemovals.size > 0;
        snapshotPayload = JSON.stringify(next.request);
        snapshotReadback = "";
        snapshotInFlight = true;
        snapshotWriter.stdinEnabled = true;
        snapshotWriter.running = true;
    }
    function finishSnapshot(answer: var, error: string): void {
        const batch = snapshotBatch;
        snapshotInFlight = false;
        snapshotBatch = null;
        lastWriteError = error;
        saveFailed = answer === null;
        if (answer === null) {
            // Not confirmed: the next save carries it again. The owner takes
            // a repeated entry or removal as the same one.
            batch.items.filter(item => list.includes(item) && !item.closed).forEach(item => unsaved.add(item));
            batch.removed.forEach(id => unsavedRemovals.add(id));
            history.reload();
        } else {
            batch.ids.forEach(id => savedIds.add(id));
            batch.removed.forEach(id => savedIds.delete(id));
            closeRemoved(answer.removed);
            // Another writer edited the file since we last knew it: read it.
            const known = answer.base === syncedDigest;
            syncedDigest = known ? answer.digest : "";
            if (known) CortetsuNotifications.adopt(answer.count);
            if (!known || (externalPending && fileDigest() !== syncedDigest))
                history.reload();
        }
        externalPending = false;
        // After a failure the retry timer decides when to save the rest too.
        if (snapshotPending && !saveFailed) saveTimer.restart();
        snapshotPending = false;
    }
    function closeRemoved(ids: var): void {
        if (ids.length === 0) return;
        const removed = new Set(ids);
        // Forgotten first: the file no longer holds them, so closing them
        // must not queue another save.
        removed.forEach(id => savedIds.delete(id));
        list.filter(item => removed.has(item.key)).forEach(item => item.close());
    }
    // Whole-history parses, counted so a test can see what one arrival costs.
    property int historyParses: 0
    property int historyChecks: 0
    function fileDigest(): string {
        historyChecks += 1;
        return Qt.md5(history.text());
    }
    function parseHistory(text: string): var {
        historyParses += 1;
        return HistoryModel.parseHistory(text);
    }
    function readSnapshot(): var {
        return parseHistory(history.text());
    }
    function restoreSnapshot(): void {
        if (clearState === null) return;
        // Restored entries have no D-Bus object: actions cannot be invoked
        // after a restart, so they come back as plain history items.
        const entries = clearState.pending ? null : readSnapshot();
        const restored = (entries ?? []).map(entry => notifComponent.createObject(root, {
            key: String(entry.id), time: new Date(entry.time ?? Date.now()),
            summary: entry.summary ?? "", body: entry.body ?? "", appIcon: entry.appIcon ?? "",
            appName: entry.appName ?? "", image: entry.image ?? "", expireTimeout: entry.expireTimeout ?? 5000,
            urgency: entry.urgency ?? NotificationUrgency.Normal, resident: entry.resident === true,
            hasActionIcons: entry.hasActionIcons === true
        }));
        restored.forEach(item => item.updateTimeStr());
        savedIds = new Set(restored.map(item => item.key));
        syncedDigest = entries === null ? "" : Qt.md5(history.text());
        list = [...list, ...restored];
        loaded = true;
        pruneHistory();
        revision += 1;
        // Also creates the file on a first run, and completes a pending clear.
        scheduleSave();
    }
    function applyExternalEdit(): void {
        if (snapshotInFlight) { externalPending = true; return; }
        if (clearState === null || clearState.pending) return;
        // The file this process already knows (its own save, or an edit it
        // applied) cannot close anything new.
        const digest = fileDigest();
        if (digest === syncedDigest) return;
        // Invalid/unreadable state is never interpreted as a clear.
        const edit = HistoryModel.externalEdit(savedIds, readSnapshot());
        if (edit === null) { CortetsuNotifications.unreadable(); return; }
        closeRemoved(edit.removed);
        savedIds = new Set(edit.savedIds);
        syncedDigest = digest;
        CortetsuNotifications.adopt(savedIds.size);
    }

    FileView {
        id: clearStorage
        path: `${root.stateDir}/notifs-clear.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            try { root.applyClearState(JSON.parse(text())); }
            catch (_) { root.clearStorageReady = false; root.lastWriteError = "INVALID_CLEAR_STATE"; }
        }
        onFileChanged: reload()
        onLoadFailed: {
            // Before the first explicit clear there is no marker. Never
            // reset an already confirmed revision if that file disappears.
            if (root.clearState === null) root.applyClearState({revision: 0, pending: false});
            else if (root.historyAwaitingClear) root.consumeHistory();
            root.clearStorageReady = false;
        }
    }
    // Also while a clear is under way: its two writes come so close that the
    // watcher can miss the second, and the clear would never end here.
    CortetsuRetryTimer {
        running: !root.clearStorageReady || root.clearState?.pending === true
        onRetry: clearStorage.reload()
    }

    FileView {
        id: dndStorage
        path: `${root.stateDir}/notification-status.json`
        watchChanges: true
        printErrors: false
        onLoaded: {
            const state = HistoryModel.parseDnd(text());
            root.dndStorageReady = state !== null;
            if (state !== null) { root.dnd = state.dnd; root.dndLoaded = true; }
        }
        onFileChanged: reload()
        onLoadFailed: root.dndStorageReady = false
    }
    // startup inventory: cortetsu:notification-status-ensure
    Process {
        id: initializeDnd
        command: ["cortetsu-notifications", "dnd", "ensure"]
        running: true
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: dndStorage.reload()
    }
    CortetsuRetryTimer {
        running: !root.dndStorageReady
        onRetry: dndStorage.reload()
    }
    function setDnd(enabled: bool): void {
        Quickshell.execDetached(["cortetsu-notifications", "dnd", enabled ? "on" : "off"]);
    }
    function toggleDnd(): void {
        Quickshell.execDetached(["cortetsu-notifications", "dnd", "toggle"]);
    }

    // startup inventory: cortetsu:notification-history-patch
    Process {
        id: snapshotWriter
        command: ["cortetsu-notifications", "patch"]
        stdout: StdioCollector { onStreamFinished: root.snapshotReadback = text }
        stderr: StdioCollector {}
        onStarted: {
            write(root.snapshotPayload);
            stdinEnabled = false;
            root.snapshotPayload = "";
        }
        onExited: (exitCode, exitStatus) => {
            if (!root.snapshotInFlight) return;
            const answer = exitCode === 0 && exitStatus === 0 ? HistoryModel.parsePatch(root.snapshotReadback) : null;
            root.finishSnapshot(answer, answer ? "" : exitCode === 0 ? "APPLY_VERIFICATION_FAILED" : "OWNER_UNAVAILABLE");
        }
    }
    Timer {
        running: root.snapshotInFlight
        interval: 7000
        onTriggered: {
            root.finishSnapshot(null, "DEADLINE_EXCEEDED");
            snapshotWriter.running = false;
        }
    }

    // notifs.json is the snapshot CortetsuNotifications and the
    // cortetsu-notifications CLI read and edit; modules cannot import this
    // singleton, so the file is the only bridge between them.
    FileView {
        id: history
        path: `${root.stateDir}/notifs.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        // Read the matching clear marker before interpreting this array. A
        // first-ever clear may create the marker before its watcher exists.
        onLoaded: { root.historyAwaitingClear = true; clearStorage.reload(); }
        onLoadFailed: if (!root.loaded) { root.historyAwaitingClear = true; clearStorage.reload(); }
        onFileChanged: reload()
    }
    Timer {
        id: saveTimer
        interval: 300
        onTriggered: root.saveSnapshot()
    }
    CortetsuRetryTimer {
        running: root.saveFailed
        onRetry: if (!root.snapshotInFlight) root.saveSnapshot()
    }
    // A lower limit applies at once, not with the next notification.
    Connections {
        target: CortetsuConfig
        function onNotificationHistoryLimitChanged(): void { root.scheduleSave(); }
        function onNotificationHistoryAppLimitChanged(): void { root.scheduleSave(); }
    }

    NotificationServer {
        id: server
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: notification => {
            notification.tracked = true;
            // The server restarts its ids at 1, so the snapshot key also
            // carries the arrival time to stay unique against restored items.
            // A muted app still reaches the history; only a critical
            // notification from it pops up.
            const muted = CortetsuConfig.mutedNotificationApps.includes(notification.appName)
                && notification.urgency !== NotificationUrgency.Critical;
            const item = notifComponent.createObject(root, {
                notification, key: `${Date.now()}-${notification.id}`, popup: root.shouldShowPopup() && !muted
            });
            root.admit(item);
        }
    }
    Component { id: notifComponent; NotifData {} }
    CortetsuShortcut {
        name: "clearNotifs"
        description: "Clear all notifications"
        onPressed: root.clear()
    }
    IpcHandler {
        target: "notifs"
        function clear(): void { root.clear(); }
        function inspect(): string {
            return JSON.stringify(root.list.map(item => ({
                id: item.notificationId,
                summary: item.summary,
                popup: item.popup,
                closed: item.closed,
                resident: item.resident,
                urgency: item.urgency,
                expireTimeout: item.expireTimeout,
                actions: item.actions.length
            })));
        }
        function isDndEnabled(): bool { return root.dnd; }
        function toggleDnd(): void { root.toggleDnd(); }
        function enableDnd(): void { root.setDnd(true); }
        function disableDnd(): void { root.setDnd(false); }
    }
}
