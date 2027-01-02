pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."
import "../services"
import "CortetsuToplevels.js" as CortetsuToplevels
import "CortetsuFullscreen.js" as Fullscreen
import "CortetsuHyprActions.js" as HyprActions
import "CortetsuHyprEventPolicy.js" as HyprEventPolicy

// First-party Hyprland contract. Keep backend access in one adapter so
// consumers do not depend on inherited service names or implementation.
Singleton {
    id: root
    readonly property var toplevels: Hyprland.toplevels
    readonly property var steamGameWindows: root.toplevels.values.filter(client =>
        root.isTaskbarToplevel(client) && root.steamGameId(client) !== "")

    function steamGameId(client): string {
        const window = client?.lastIpcObject;
        return /^steam_app_([1-9][0-9]{0,11})$/i.exec(window?.class ?? "")?.[1]
            ?? /^steam_app_([1-9][0-9]{0,11})$/i.exec(window?.initialClass ?? "")?.[1] ?? "";
    }
    readonly property var workspaces: Hyprland.workspaces
    readonly property var monitors: Hyprland.monitors
    readonly property bool usingLua: Hyprland.usingLua
    readonly property var focusedToplevel: Hyprland.activeToplevel
    readonly property var activeToplevel: isTaskbarToplevel(Hyprland.activeToplevel) ? Hyprland.activeToplevel : null
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property int activeWsId: focusedWorkspace?.id ?? 1
    // A fullscreen window on the focused workspace: shortcuts and IPC do not
    // open guarded surfaces over it, and idle holds the screen. Derived from
    // focusedWorkspace: with Hyprland 0.56 (Lua) HyprlandMonitor.focused stays
    // false, so never look for the focused monitor through that property.
    readonly property bool focusedFullscreen: Fullscreen.hasFullscreen(focusedWorkspace?.toplevels.values.map(t => t.lastIpcObject))
    // A fullscreen window on any monitor: for work that should not run behind
    // a game or a video wherever it is (the wallpaper rotation).
    readonly property bool anyFullscreen: Fullscreen.hasFullscreen(Hyprland.toplevels.values.map(t => t.lastIpcObject))

    // The same for one screen: what it shows, whichever has the focus.
    function fullscreenOn(screen: var): bool {
        return Fullscreen.hasFullscreen(Fullscreen.shownWorkspace(monitorFor(screen), root.workspaces.values)?.toplevels.values.map(t => t.lastIpcObject));
    }

    // Keyboard state has one reader and no polling. The layout follows
    // Hyprland's `activelayout` event; Caps Lock and Num Lock have no event, so
    // keybinds.lua binds both keys, without consuming them, to `lockKeys`.
    property bool keyboardKnown: false
    property bool capsLock: false
    property bool numLock: false
    property string kbLayout: ""
    property string kbLayoutFull: ""
    property string keyboardName: ""
    property bool keyboardStale: false

    // A change during a probe may be missing from its answer: ask again after it.
    function refreshKeyboard(): void {
        if (keyboardProbe.running)
            keyboardStale = true;
        else
            keyboardProbe.running = true;
    }

    // Caps Lock turns on when pressed and off when released, so both count. The
    // short wait lets the compositor apply the key before it is asked.
    function lockKeyUsed(): void { lockKeyDelay.restart(); }

    function acceptKeyboardState(raw: string): void {
        let keyboard = null;
        try {
            const keyboards = JSON.parse(raw)?.keyboards ?? [];
            keyboard = keyboards.find(device => device.main) ?? keyboards[0] ?? null;
        } catch (_) {}
        if (!keyboard) {
            keyboardKnown = false;
            return;
        }
        const name = String(keyboard.name ?? "");
        const sameKeyboard = keyboardKnown && keyboardName === name;
        const previousCapsLock = capsLock;
        const previousNumLock = numLock;
        const previousLayout = kbLayoutFull || kbLayout;
        const codes = String(keyboard.layout ?? "").split(",").map(code => code.trim());
        capsLock = keyboard.capsLock === true;
        numLock = keyboard.numLock === true;
        kbLayout = codes[Number(keyboard.active_layout_index ?? 0)] ?? codes[0] ?? "";
        kbLayoutFull = String(keyboard.active_keymap ?? "").trim();
        keyboardName = name;
        keyboardKnown = true;

        if (!sameKeyboard)
            return;
        if (CortetsuConfig.toastCapsLockChanged && previousCapsLock !== capsLock)
            CortetsuToaster.toast(qsTr("Caps Lock"), capsLock ? qsTr("Activado") : qsTr("Desactivado"), "keyboard_capslock");
        if (CortetsuConfig.toastNumLockChanged && previousNumLock !== numLock)
            CortetsuToaster.toast(qsTr("Num Lock"), numLock ? qsTr("Activado") : qsTr("Desactivado"), "pin");
        const layout = kbLayoutFull || kbLayout;
        if (CortetsuConfig.toastKbLayoutChanged && previousLayout && previousLayout !== layout)
            CortetsuToaster.toast(qsTr("Distribución del teclado"), layout, "keyboard");
    }

    Component.onCompleted: {
        refreshKeyboard();
        refreshClients();
        if (focusedToplevel)
            focusRecency = CortetsuToplevels.touchRecency(focusRecency, focusedToplevel.address);
    }

    // startup inventory: cortetsu:keyboard-state (once at startup, then on demand)
    Process {
        id: keyboardProbe
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector { onStreamFinished: root.acceptKeyboardState(text) }
        onExited: {
            if (!root.keyboardStale)
                return;
            root.keyboardStale = false;
            lockKeyDelay.restart();
        }
    }

    Timer {
        id: lockKeyDelay
        interval: 50
        onTriggered: root.refreshKeyboard()
    }

    CortetsuShortcut {
        name: "lockKeys"
        description: "Caps Lock or Num Lock was used"
        onPressed: root.lockKeyUsed()
        onReleased: root.lockKeyUsed()
    }

    // Quickshell never removes closed toplevels, and late events recreate them,
    // so the compositor's own list decides what is open. Null until the first
    // answer: nothing hidden. A failed probe keeps the last good list.
    property var liveAddresses: null
    property int clientsQueryCount: 0
    property int clientsQueryTotalMs: 0
    property int clientsQueryMaxMs: 0
    property real clientsQueryStartedAt: 0
    property int eventToplevelRefreshCalls: 0
    property int windowTitleRefreshCalls: 0

    // Quickshell connects to Hyprland's event socket once and never reconnects,
    // and Hyprland drops a client that has 64 events queued (EventManager,
    // MAX_QUEUED_EVENTS), for example after the shell stalled during a burst.
    // From then on every Hyprland-driven value goes stale. A workspace change
    // always produces an event, so after one of our own workspace dispatches
    // the lack of any event is checked once against j/activeworkspace. No
    // polling: the check only follows user actions.
    property double lastEventAt: 0
    // Once per event. lastEventAt has millisecond steps, so the second event
    // of a burst may leave it unchanged.
    signal eventHandled()
    signal configReloaded()
    // XWAY-02/SPWS-03: each full resnapshot gets a new epoch and time, and
    // each monitor keeps the time of the last event naming it (focus, add,
    // workspace moved to it) or of the last resnapshot. Epoch 0 and no
    // snapshot time mean the start-up model has not been re-read since:
    // that is reported as unknown age, not as fresh.
    property int snapshotEpoch: 0
    property double snapshotAt: 0
    property var monitorEventAt: ({})
    property bool eventStreamLost: false
    property double streamCheckSince: 0

    function expectWorkspaceEvent(): void {
        streamCheckSince = Date.now();
        streamCheck.restart();
    }

    // UMB-02: a surface that is about to show Hyprland's state (Overview, the
    // window switcher) asks once whether the stream is still alive. Same
    // deferred check as after our own workspace dispatch (1.5 s later, off the
    // open path), so a stream lost while nobody acted is found at the next
    // opening instead of never. Nothing runs while the shell sits idle. A
    // fallback already reading the socket needs no check, and a check in
    // flight already covers this opening.
    function checkEventStream(): void {
        if (eventStreamLost || streamCheck.running || activeWorkspaceProbe.running)
            return;
        expectWorkspaceEvent();
    }

    function acceptActiveWorkspace(raw: string): void {
        let live = null;
        try {
            live = JSON.parse(raw)?.id;
        } catch (_) {}
        if (!Number.isInteger(live) || live === focusedWorkspace?.id || lastEventAt >= streamCheckSince)
            return;
        if (!eventStreamLost)
            console.warn(eventSocketPath
                ? "CortetsuHypr: Hyprland event stream lost; Cortetsu reads the event socket itself from now on"
                : "CortetsuHypr: Hyprland event stream lost and its socket path is unknown; restart the shell");
        eventStreamLost = true;
        // The fallback stream resnapshots when it connects; without a path
        // this one-off resnapshot is all that can be done.
        if (!eventSocketPath)
            resnapshot();
    }

    Timer {
        id: streamCheck
        interval: 1500
        onTriggered: {
            if (root.lastEventAt < root.streamCheckSince && !activeWorkspaceProbe.running)
                activeWorkspaceProbe.running = true;
        }
    }

    Process {
        id: activeWorkspaceProbe
        command: ["hyprctl", "-j", "activeworkspace"]
        stdout: StdioCollector { onStreamFinished: root.acceptActiveWorkspace(text) }
    }

    function refreshClients(): void {
        if (!clientsProbe.running) {
            clientsQueryCount += 1;
            clientsQueryStartedAt = Date.now();
            clientsProbe.epoch = snapshotEpoch;
            clientsProbe.running = true;
        }
    }

    function finishClientsQuery(): void {
        if (clientsQueryStartedAt <= 0)
            return;
        const elapsed = Math.max(0, Date.now() - clientsQueryStartedAt);
        clientsQueryTotalMs += elapsed;
        clientsQueryMaxMs = Math.max(clientsQueryMaxMs, elapsed);
        clientsQueryStartedAt = 0;
    }

    function refreshToplevelsFromEvent(name: string): void {
        eventToplevelRefreshCalls += 1;
        if (name === "windowtitle")
            windowTitleRefreshCalls += 1;
        Hyprland.refreshToplevels();
    }

    // An answer asked for before the last resnapshot describes a compositor
    // state that was already declared lost: it is dropped, and the resnapshot
    // has its own query behind it.
    function acceptClients(raw: string, epoch: int): void {
        if (epoch !== snapshotEpoch)
            return;
        const live = CortetsuToplevels.liveAddresses(raw);
        if (!live)
            return;
        liveAddresses = live;
        const recency = focusRecency.filter(key => CortetsuToplevels.isLive(live, key));
        if (recency.length !== focusRecency.length)
            focusRecency = recency;
    }

    // startup inventory: cortetsu:window-list (once at startup, then when a window opens or closes)
    Process {
        id: clientsProbe
        property int epoch: 0
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector { onStreamFinished: root.acceptClients(text, clientsProbe.epoch) }
        onExited: root.finishClientsQuery()
    }

    // One probe per burst of window events. A probe already in flight may
    // predate the change, so the timer waits for it and asks again.
    Timer {
        id: clientsProbeDelay
        interval: 40
        onTriggered: {
            if (clientsProbe.running)
                restart();
            else
                root.refreshClients();
        }
    }

    Connections {
        target: Hyprland.toplevels
        function onValuesChanged(): void { clientsProbeDelay.restart(); }
    }

    function dispatch(request: string): void {
        Hyprland.dispatch(request)
    }

    function dispatchAction(action: var): bool {
        if (!action || typeof action.lua !== "string" || typeof action.legacy !== "string")
            return false;
        const request = usingLua ? action.lua : action.legacy;
        if (request.length === 0)
            return false;
        Hyprland.dispatch(request);
        return true;
    }

    function focusWorkspace(workspace: var): bool {
        const sent = dispatchAction(HyprActions.focusWorkspace(workspace));
        if (sent && workspace !== focusedWorkspace?.id)
            expectWorkspaceEvent();
        return sent;
    }

    function toggleSpecialWorkspace(name: string): bool {
        return dispatchAction(HyprActions.toggleSpecialWorkspace(name));
    }

    // The launcher window that has the keyboard, set by LauncherHost.
    property var keyboardLayer: null
    onKeyboardLayerChanged: if (!keyboardLayer && focusDelay.running) focusDelay.triggered()

    // Picked in the launcher, whose layer still holds the keyboard: Hyprland
    // would call the window active without ever giving it the keyboard, and
    // asking again changes nothing. It is asked for once the layer lets go.
    function focusWindow(address: string): bool {
        const action = HyprActions.focusWindow(address);
        if (!action)
            return false;
        focusDelay.stop();
        if (!keyboardLayer)
            return root.focusAndRaise(action);
        focusDelay.action = action;
        focusDelay.restart();
        return true;
    }

    // Hyprland focuses a covered floating window where it is.
    function focusAndRaise(action: var): bool {
        return dispatchAction(action) && dispatchAction(HyprActions.raiseFocused());
    }

    // Only the limit: a launcher that stays open does not swallow the request.
    Timer {
        id: focusDelay
        property var action: null
        interval: 400
        onTriggered: {
            stop();
            root.focusAndRaise(action);
        }
    }

    // Ctrl+V in the window that has the focus. On an empty workspace the last
    // window is still given: it is out of sight, and nothing is pasted there.
    function pasteHere(image: bool): bool {
        const target = focusedToplevel;
        return !!target?.wayland?.activated && dispatchAction(HyprActions.paste(target.address,
            target.wayland.appId, image));
    }

    function closeWindow(address: string): bool {
        return dispatchAction(HyprActions.closeWindow(address));
    }

    function toggleFloat(address: string): bool {
        return dispatchAction(HyprActions.toggleFloat(address));
    }

    function togglePin(address: string): bool {
        return dispatchAction(HyprActions.togglePin(address));
    }

    function killWindow(address: string): bool {
        return dispatchAction(HyprActions.killWindow(address));
    }

    function moveWindow(address: string, workspace: var, follow: bool): bool {
        return dispatchAction(HyprActions.moveWindow(address, workspace, follow));
    }

    function moveCursor(x: real, y: real): bool {
        return dispatchAction(HyprActions.moveCursor(x, y));
    }

    // Every output is dark because the shell asked for it (idle). Compositor
    // events do not report DPMS, so this is only what this shell did: a screen
    // switched off elsewhere reads as on. The lock stops its probes while true.
    property bool idleDpmsOff: false

    // Only this singleton writes idleDpmsOff. The lock calls this on a key:
    // a key turns the outputs on whatever DPMS said (misc.key_press_enables_dpms),
    // so a lost "on" from the idle monitor cannot leave the lock's probes paused.
    function markOutputsLit(): void {
        idleDpmsOff = false;
    }

    function setDpms(on: bool, monitor: var): bool {
        const done = dispatchAction(monitor === undefined ? HyprActions.dpms(on) : HyprActions.dpms(on, monitor));
        if (done && monitor === undefined)
            idleDpmsOff = !on;
        return done;
    }

    function exitHyprland(): bool {
        return dispatchAction(HyprActions.exit());
    }

    function monitorFor(screen): var {
        const name = screen?.name ?? "";
        return Hyprland.monitors.values.find(monitor => monitor.name === name) ?? null;
    }

    // The windows the overview and the Alt+Tab switcher list: taskbar windows
    // on a real workspace. Workspace 0 is normally an orphan or helper surface
    // during state transitions; special workspaces count.
    function isListedToplevel(client): bool {
        if (!isTaskbarToplevel(client))
            return false;
        const ws = client.workspace;
        if (!ws)
            return false;
        return (ws.name?.startsWith("special:") ?? false) || ws.id > 0;
    }

    // Brings a window to the front, switching workspace or monitor if needed.
    // Re-selecting the workspace already in focus is skipped: with
    // `workspace_back_and_forth` it would jump back to the previous one.
    // Nothing happens when the window closed meanwhile, and a workspace switch
    // Hyprland was never sent (invalid name) does not get a focus after it.
    function focusToplevel(client): bool {
        const plan = CortetsuToplevels.focusPlan(liveAddresses, client, focusedWorkspace?.id);
        if (!plan)
            return false;
        if (plan.workspace !== null && !focusWorkspace(plan.workspace))
            return false;
        return focusWindow(plan.address);
    }

    // Windows that asked for attention (`urgent>>ADDRESS`), keyed like
    // CortetsuToplevels.addressKey. Cleared when the window takes focus or
    // closes. HyprlandToplevel does not expose an urgent flag.
    property var urgentAddresses: ({})

    // Windows by focus recency, the focused one first (see
    // CortetsuToplevels.touchRecency). The Alt+Tab switcher orders by it.
    property var focusRecency: []
    onFocusedToplevelChanged: if (focusedToplevel)
        focusRecency = CortetsuToplevels.touchRecency(focusRecency, focusedToplevel.address)

    function isTaskbarToplevel(client): bool {
        if (!client)
            return false;
        const window = client.lastIpcObject ?? {};
        const windowClass = window.class ?? "";
        const initialClass = window.initialClass ?? "";
        const title = window.title ?? "";
        const initialTitle = window.initialTitle ?? "";
        // Hyprland can retain an unmapped helper surface briefly after its
        // owner closes. It must not become a taskbar or overview item.
        if (window.mapped === false)
            return false;
        if (!CortetsuToplevels.isLive(liveAddresses, client.address))
            return false;
        if (Number.isFinite(Number(window.pid)) && Number(window.pid) <= 0)
            return false;
        if ((window.xwayland ?? false) && !windowClass && !title)
            return false;
        if (/^(QtWebEngineProcess\.exe|QtWebEngineProcess)$/.test(windowClass) || /^(QtWebEngineProcess\.exe|QtWebEngineProcess)$/.test(initialClass))
            return false;
        return !/^(Wine System Tray|System Tray|Qt Tray Icon Window|TrayWindow|win[0-9]+)$/i.test(title)
            && !/^(Wine System Tray|System Tray|Qt Tray Icon Window|TrayWindow|win[0-9]+)$/i.test(initialTitle);
    }

    function handleEvent(name: string, data: string, selfParsed: bool): void {
        root.lastEventAt = Date.now();
        root.eventHandled();
        const monitor = HyprEventPolicy.monitorOf(name, data);
        if (monitor) {
            const stamps = Object.assign({}, root.monitorEventAt);
            if (name.startsWith("monitorremoved"))
                delete stamps[monitor];
            else
                stamps[monitor] = root.lastEventAt;
            root.monitorEventAt = stamps;
        }
        root.urgentAddresses = CortetsuToplevels.urgentAfter(root.urgentAddresses, name, data);
        if (name === "openwindow" || name === "closewindow")
            clientsProbeDelay.restart();
        if (name === "activelayout")
            root.refreshKeyboard();
        if (name === "configreloaded")
            root.configReloaded();
        if (name === "focusedmon" || name === "workspace")
            root.saidFocus = HyprEventPolicy.focusOf(name, data);
        const plan = HyprEventPolicy.refreshPlan(name, selfParsed);
        if (plan.refreshMonitors)
            Hyprland.refreshMonitors();
        if (plan.refreshWorkspaces)
            Hyprland.refreshWorkspaces();
        if (plan.refreshToplevels)
            root.refreshToplevelsFromEvent(name);
    }

    // What the last focus or workspace event said. The answer to a question
    // made before that event may arrive after it, and Quickshell takes it: the
    // focus then goes back to where it was. Asked once more, and only then.
    property var saidFocus: null
    onFocusedMonitorChanged: Qt.callLater(root.checkFocus)
    onFocusedWorkspaceChanged: Qt.callLater(root.checkFocus)
    function checkFocus(): void {
        if (!HyprEventPolicy.contradicts(root.saidFocus, root.focusedMonitor?.name, root.focusedWorkspace?.name))
            return;
        root.saidFocus = null;
        Hyprland.refreshMonitors();
    }

    // Whole model from the request socket, which stays usable when the
    // event stream is gone: monitors, workspaces, windows and keyboard.
    function resnapshot(): void {
        root.snapshotEpoch++;
        root.snapshotAt = Date.now();
        // The resnapshot re-reads every monitor: each current one is as
        // fresh as it, and a monitor removed while events were lost goes.
        const stamps = {};
        for (const monitor of Hyprland.monitors.values)
            if (monitor?.name)
                stamps[monitor.name] = root.snapshotAt;
        root.monitorEventAt = stamps;
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        // Through the delay: it waits for a query already in flight, whose
        // answer belongs to the previous epoch, and then asks again.
        clientsProbeDelay.restart();
        root.refreshKeyboard();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event): void {
            root.handleEvent(event.name, event.data, true);
        }
    }

    // UMB-02: once Quickshell's stream is lost, Cortetsu reads the event
    // socket itself, reconnecting with a new epoch and a full resnapshot.
    readonly property string eventSocketPath: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR") || "";
        const instance = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "";
        return runtime && /^[A-Za-z0-9_.-]+$/.test(instance) ? `${runtime}/hypr/${instance}/.socket2.sock` : "";
    }
    property CortetsuHyprEventStream eventStream: CortetsuHyprEventStream {
        active: root.eventStreamLost
        path: root.eventSocketPath
        onEvent: (name, data) => root.handleEvent(name, data, false)
        onResynced: root.resnapshot()
    }
}
