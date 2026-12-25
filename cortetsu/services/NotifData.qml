pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../modules"
import "../modules/CortetsuNotificationModel.js" as NotificationModel

QtObject {
    id: root
    property bool popup: false
    property bool closed: false
    property bool interactionActive: false
    // The cards with the pointer or the keyboard on them. One card letting go
    // (reused for another notification, or drawn on another screen) must not
    // resume the expiry while another still holds it.
    property var holders: new Set()
    property var locks: new Set()
    property bool dismissalRequested: false
    property date time: new Date()
    property string timeStr: qsTr("ahora")
    property Notification notification
    property string notificationId: ""
    property string key: ""
    property string summary: ""
    property string body: ""
    property string appIcon: ""
    property string appName: ""
    property string image: ""
    property var hints: ({})
    property real expireTimeout: 5000
    property int urgency: NotificationUrgency.Normal
    property bool resident: false
    property bool hasActionIcons: false
    property list<var> actions: []
    readonly property Timer timer: Timer {
        running: root.popup && root.expireTimeout > 0 && !root.interactionActive
        interval: root.expireTimeout
        onTriggered: root.popup = false
    }

    // Its shorter time on a screen with a fullscreen window, 0 when it has
    // none; the other screens keep it until expireTimeout.
    property real fullscreenTimeout: 0
    property bool fullscreenDone: false
    readonly property Timer fullscreenTimer: Timer {
        running: root.popup && root.fullscreenTimeout > 0 && !root.fullscreenDone && !root.interactionActive
        interval: root.fullscreenTimeout
        onTriggered: { root.fullscreenDone = true; Notifs.revision += 1; }
    }

    // The sender closed it: an action that is not resident was invoked, or the
    // app called CloseNotification. Our own dismissals arrive here too and
    // find it already closed.
    readonly property Connections senderClosed: Connections {
        target: root.notification
        function onClosed(): void { root.close(); }
    }

    onPopupChanged: Notifs.notePopup(root)
    onClosedChanged: Notifs.noteClosed(root)

    function updateTimeStr(): void {
        const minutes = Math.floor((Date.now() - root.time.getTime()) / 60000);
        if (minutes < 1) root.timeStr = qsTr("ahora");
        else if (minutes < 60) root.timeStr = qsTr("%1 min").arg(minutes);
        else if (minutes < 1440) root.timeStr = qsTr("%1 h").arg(Math.floor(minutes / 60));
        else root.timeStr = qsTr("%1 d").arg(Math.floor(minutes / 1440));
    }
    function setInteracting(owner: Item, active: bool): void {
        if (active) holders.add(owner);
        else holders.delete(owner);
        interactionActive = holders.size > 0;
    }
    function lock(item: Item): void { locks.add(item); }
    function unlock(item: Item): void {
        locks.delete(item);
        if (closed && locks.size === 0)
            dismissAndRemove();
    }

    function dismissAndRemove(): void {
        if (dismissalRequested)
            return;

        dismissalRequested = true;
        if (notification)
            notification.dismiss();
        Notifs.remove(root);
    }

    function close(): void {
        if (closed)
            return;

        // Remove the live popup before the delegate destruction handshake.
        // Otherwise a dismissed notification stays in Notifs.popups() with
        // opacity 0 while the UI lock keeps the model item alive.
        popup = false;
        closed = true;
        if (locks.size === 0)
            dismissAndRemove();
    }

    readonly property var liveContent: notification ? ({
        sentTimeout: notification.expireTimeout,
        fields: {
            summary: notification.summary, body: notification.body,
            appIcon: notification.appIcon, appName: notification.appName, image: notification.image,
            hints: notification.hints, urgency: notification.urgency,
            resident: notification.resident, hasActionIcons: notification.hasActionIcons,
            actions: notification.actions.map(action => ({
                identifier: action.identifier, text: action.text, invoke: () => {
                    CortetsuProcessLauncher.crashReport(action.identifier);
                    if (action.identifier === "cortetsu-portal:open")
                        Connectivity.openPortal();
                    action.invoke();
                }
            }))
        }
    }) : null

    function refreshLiveContent(): void {
        if (root.closed || !root.liveContent) return;
        Object.assign(root, root.liveContent.fields);
        const timeouts = NotificationModel.popupTimeouts(root.liveContent.sentTimeout,
            CortetsuConfig.notificationDefaultExpireTimeout, CortetsuConfig.notificationExpire,
            CortetsuConfig.notificationFullscreenExpireTimeout, Notifs.fullscreenEverywhere());
        root.expireTimeout = timeouts.expire;
        root.fullscreenTimeout = timeouts.fullscreen;
        root.fullscreenDone = false;
        if (timer.running) timer.restart();
        if (fullscreenTimer.running) fullscreenTimer.restart();
        Notifs.noteChanged(root);
    }

    onLiveContentChanged: if (notificationId && liveContent) Qt.callLater(root.refreshLiveContent)

    Component.onCompleted: {
        if (!notification) return;
        notificationId = notification.id;
        refreshLiveContent();
    }
}
