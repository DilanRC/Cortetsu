pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "CortetsuOverlayPolicy.js" as OverlayPolicy
import "CortetsuToplevels.js" as Toplevels
import "WindowPrivacy.js" as WindowPrivacy
import "overview/OverviewKeys.js" as OverviewKeys
import "switcher"
import "switcher/SwitcherLogic.js" as Logic

// Alt+Tab window switcher (docs/SWITCHER.md). Hyprland binds Alt+Tab and
// Shift+Alt+Tab to the `switcher` and `switcherPrev` globals; the surface maps
// at once and takes the keyboard, so the release of Alt reaches it (a bind on
// the Alt key itself does not fire after Alt+Tab). The view appears after
// `showDelayMs`: a quick tap focuses the previous window without drawing
// anything. Like the file chooser it is not one of the per-screen flags of
// SurfaceRegistry.js: one instance for the seat, on the focused screen, with no
// state of its own in ScreenState. Opening it still closes the Hub popouts and
// every exclusive surface, like the overview.
Scope {
    id: root

    // Quiet window for a tap, a delay and not a motion token: those are 0 with
    // reduced motion, and the tap must not flash then either.
    readonly property int showDelayMs: 120
    property var lockController: null

    // Mapped (holds the keyboard), and drawn (past the delay or navigating).
    property bool open: false
    property bool shown: false
    property var screen: null
    // The drawn view while it exists (SwitcherStrip or SwitcherIcons sets it):
    // `rowLength` (windows per row, for up and down) and `cardCentres()` (for
    // `inspect`).
    property var view: null
    property string focusedMonitor: ""
    property var entries: []
    property int index: -1
    // For the last opening, -1 until measured: milliseconds from the global to
    // the first frame of the (still empty) surface, and from the view being
    // asked for to its first frame (to within one frame: a frame already under
    // way when the view is requested can be the one counted; `strip` in the
    // name and in `inspect` predates the second view and means either).
    property real surfaceFrameMs: -1
    property real stripFrameMs: -1
    property double openedAt: 0
    property double shownAt: 0

    readonly property var selected: root.index >= 0 && root.index < root.entries.length ? root.entries[root.index] : null

    function activeScreen(): var {
        const monitor = CortetsuHypr.focusedMonitor;
        return CortetsuScreens.screens.find(screen => CortetsuHypr.monitorFor(screen) === monitor)
            ?? CortetsuScreens.screens[0] ?? null;
    }

    // Plain records of the listed windows: what Logic works on. `client` rides
    // along for the thumbnail and the focus dispatch.
    function snapshot(): var {
        const streams = CortetsuAudio.streams.map(node => ({
            pid: Number(node?.properties?.["application.process.id"]),
            binary: String(node?.properties?.["application.process.binary"] ?? "")
        }));
        return CortetsuHypr.toplevels.values.filter(client => CortetsuHypr.isListedToplevel(client)).map(client => {
            const window = client.lastIpcObject ?? {};
            const record = {
                address: String(window.address ?? ""),
                class: String(window.class ?? ""),
                initialClass: String(window.initialClass ?? ""),
                title: WindowPrivacy.title(window.class, String(client.title ?? window.title ?? ""), CortetsuConfig.privateApps, qsTr("Ventana privada")),
                workspaceId: client.workspace?.id ?? 0,
                workspaceName: String(client.workspace?.name ?? ""),
                monitor: String(client.workspace?.monitor?.name ?? client.monitor?.name ?? ""),
                pid: Number(window.pid),
                recency: Toplevels.recencyOf(CortetsuHypr.focusRecency, window.address),
                focusHistoryID: Number(window.focusHistoryID),
                urgent: Toplevels.isUrgent(CortetsuHypr.urgentAddresses, window.address),
                client
            };
            record.audio = Logic.matchAudio(streams, record);
            return record;
        });
    }

    // The overview does the same (OverviewController.closeAllPopouts); the
    // popout gates pin that function in the controller, so it is spelled out here.
    function closeAllPopouts(): void {
        for (const screen of CortetsuScreens.screens) {
            const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
            if (popouts)
                popouts.close();
        }
    }

    function openSwitcher(backwards: bool): bool {
        if (root.open || root.lockController?.lockReady)
            return false;
        const records = Logic.order(root.snapshot());
        const target = root.activeScreen();
        if (records.length === 0 || !target)
            return false;
        root.closeAllPopouts();
        OverlayPolicy.closeExclusiveEverywhere(CortetsuShellState.allStates());
        root.screen = target;
        root.focusedMonitor = CortetsuHypr.focusedMonitor?.name ?? "";
        root.entries = records;
        root.index = Logic.initialIndex(records.length, backwards);
        root.surfaceFrameMs = -1;
        root.stripFrameMs = -1;
        root.openedAt = Date.now();
        root.shown = false;
        root.open = true;
        showTimer.restart();
        CortetsuHypr.checkEventStream();
        return true;
    }

    // Unmaps the surface and drops every record (and with them the thumbnails).
    function dismiss(): void {
        showTimer.stop();
        root.movesPending = false;
        root.openedByKey = false;
        root.open = false;
        root.shown = false;
        root.entries = [];
        root.index = -1;
    }

    function commit(): void {
        root.dropGone();
        if (!root.open)
            return;
        const entry = root.selected;
        root.dismiss();
        // The surface lets go of the keyboard first; focusing the window while
        // it still held it would leave the window focused but keyless.
        if (entry)
            Qt.callLater(() => CortetsuHypr.focusToplevel(entry.client));
    }

    function cancel(): void {
        if (root.open)
            root.dismiss();
    }

    // Tab, Shift+Tab, the arrows and the wheel. Opens the switcher when closed.
    function advance(delta: int): void {
        if (!root.open) {
            if (!root.openSwitcher(delta < 0))
                root.openedByKey = false;
            return;
        }
        root.shown = true;
        root.index = Logic.step(root.index, delta, root.entries.length);
    }

    // Opened by Alt+Tab and not over IPC, where no Alt is held to begin with.
    property bool openedByKey: false

    function advanceByKey(delta: int): void {
        if (!root.open)
            root.openedByKey = true;
        root.advance(delta);
    }

    function select(position: int): void {
        if (position >= 0 && position < root.entries.length) {
            root.shown = true;
            root.index = position;
        }
    }

    function activate(position: int): void {
        root.select(position);
        root.commit();
    }

    function closeSelected(): void {
        const entry = root.selected;
        if (!entry)
            return;
        CortetsuHypr.closeWindow(entry.address);
        const rest = Logic.afterClose(root.entries, root.index, root.index);
        root.shown = true;
        root.entries = rest.records;
        root.index = rest.index;
        if (rest.records.length === 0)
            root.dismiss();
    }

    // A window that closes by itself takes its card with it, so letting go of
    // Alt always lands on one that exists. Quickshell keeps the ones whose
    // closing it never heard of (a cut with Hyprland), so the compositor's own
    // list counts too.
    function dropGone(): void {
        if (!root.open)
            return;
        const live = CortetsuHypr.toplevels.values;
        const rest = Logic.withoutGone(root.entries, root.index, entry => live.includes(entry.client)
            && Toplevels.isLive(CortetsuHypr.liveAddresses, entry.address));
        if (rest.records.length === root.entries.length)
            return;
        root.entries = rest.records;
        root.index = rest.index;
        if (rest.records.length === 0)
            root.dismiss();
    }

    function screenIndex(): int {
        return Math.max(0, Quickshell.screens.indexOf(root.screen));
    }

    // Alt+digit: the same ten workspaces as the overview's digits; silent, the
    // switcher stays and the card's badge follows.
    function moveSelected(slot: int): void {
        const entry = root.selected;
        const ids = OverviewKeys.workspaceIds(root.focusedMonitor, root.screenIndex());
        const workspace = ids[slot];
        if (!entry || !workspace)
            return;
        CortetsuHypr.moveWindow(entry.address, workspace, false);
        const monitor = CortetsuHypr.workspaces.values.find(ws => ws.id === workspace)?.monitor?.name ?? "";
        root.shown = true;
        root.entries = Logic.withWorkspace(root.entries, root.index, workspace, monitor);
        root.movesPending = true;
    }

    // The badge above is a guess until Hyprland answers: whenever the model
    // changes or an event arrives while the switcher is open after a move,
    // each record takes the workspace its window is really on. Idempotent and
    // cheap (one pass over the listed windows); nothing runs per frame, and
    // nothing at all until a window was moved. Limit: a move Hyprland refuses
    // changes nothing and emits nothing, so its badge is corrected at the
    // next event (focus, title, any) rather than at once.
    property bool movesPending: false

    function reconcileBadges(): void {
        if (!root.open || !root.movesPending)
            return;
        const live = CortetsuHypr.toplevels.values.filter(client => CortetsuHypr.isListedToplevel(client)).map(client => ({
            address: String(client.lastIpcObject?.address ?? ""),
            workspaceId: client.workspace?.id ?? 0,
            workspaceName: String(client.workspace?.name ?? ""),
            monitor: String(client.workspace?.monitor?.name ?? client.monitor?.name ?? "")
        }));
        root.entries = Logic.reconcileWorkspace(root.entries, live);
    }

    // Every key the surface receives, with Alt held or not.
    function handleKey(key: int, modifiers: int, text: string, scan: int): void {
        const action = Logic.keyAction(key, modifiers, text, scan);
        switch (action.type) {
        case "release":
        case "altGone":
        case "commit":
            root.commit();
            break;
        case "cancel":
            root.cancel();
            break;
        case "step":
            root.advance(action.delta);
            break;
        case "row":
            root.advance(action.delta * (root.view?.rowLength ?? 1));
            break;
        case "sameApp":
            root.shown = true;
            root.index = Logic.sameApp(root.entries, root.index, action.delta);
            break;
        case "letter": {
            const found = Logic.letterJump(root.entries, root.index, action.letter);
            if (found >= 0) {
                root.shown = true;
                root.index = found;
            }
            break;
        }
        case "close":
            root.closeSelected();
            break;
        case "move":
            root.moveSelected(action.slot);
            break;
        }
    }

    // Reported by the surface at every frame it presents while open.
    function frameSwapped(): void {
        if (!root.open)
            return;
        const now = Date.now();
        if (root.surfaceFrameMs < 0)
            root.surfaceFrameMs = now - root.openedAt;
        if (root.shown && root.stripFrameMs < 0)
            root.stripFrameMs = now - root.shownAt;
    }

    function inspect(): var {
        return {
            open: root.open,
            visible: root.shown,
            index: root.index,
            screen: root.screen?.name ?? "",
            focusedMonitor: root.focusedMonitor,
            surfaceFrameMs: root.surfaceFrameMs,
            cards: root.view?.cardCentres() ?? [],
            stripFrameMs: root.stripFrameMs,
            entries: root.entries.map(entry => ({
                address: entry.address,
                class: entry.class,
                title: entry.title,
                workspace: entry.workspaceId,
                badges: {
                    workspace: Logic.workspaceBadge(entry),
                    monitor: entry.monitor !== root.focusedMonitor ? entry.monitor : "",
                    urgent: entry.urgent,
                    audio: entry.audio
                }
            }))
        };
    }

    onShownChanged: if (root.shown) root.shownAt = Date.now()

    Connections {
        target: CortetsuHypr
        enabled: root.open
        function onLiveAddressesChanged(): void { root.dropGone(); }
    }

    Connections {
        target: CortetsuHypr
        enabled: root.open && root.movesPending
        // After the burst: the window model has then taken every event in it.
        function onEventHandled(): void { Qt.callLater(root.reconcileBadges); }
    }

    Connections {
        target: CortetsuHypr.toplevels
        enabled: root.open
        function onValuesChanged(): void {
            root.dropGone();
            root.reconcileBadges();
        }
    }

    Timer {
        id: showTimer
        interval: root.showDelayMs
        onTriggered: if (root.open) root.shown = true
    }

    // A lock that engages with the view up wins the keyboard; drop it.
    Connections {
        target: root.lockController
        function onLockReadyChanged(): void {
            if (root.lockController?.lockReady)
                root.cancel();
        }
    }

    // The surface lives only while open: no window at rest, and the chosen
    // view (and the strip's captures) only while shown.
    LazyLoader {
        active: root.open

        SwitcherSurface {
            controller: root
        }
    }

    // qmllint disable unresolved-type
    CortetsuShortcut {
        // qmllint enable unresolved-type
        name: "switcher"
        description: "Alt+Tab window switcher: next"
        onPressed: root.advanceByKey(1)
    }

    // qmllint disable unresolved-type
    CortetsuShortcut {
        // qmllint enable unresolved-type
        name: "switcherPrev"
        description: "Alt+Tab window switcher: previous"
        onPressed: root.advanceByKey(-1)
    }

    // Hyprland: Alt was already up when the surface mapped (keybinds.lua).
    // qmllint disable unresolved-type
    CortetsuShortcut {
        // qmllint enable unresolved-type
        name: "switcherCommit"
        description: "Alt+Tab window switcher: focus the selected window"
        onPressed: if (root.openedByKey) root.commit()
    }

    IpcHandler {
        target: "switcher"

        function next(): void {
            root.advance(1);
        }

        function prev(): void {
            root.advance(-1);
        }

        function commit(): void {
            root.commit();
        }

        function cancel(): void {
            root.cancel();
        }

        function isOpen(): bool {
            return root.open;
        }

        // JSON for tests: state, selection and each card's badges.
        function inspect(): string {
            return JSON.stringify(root.inspect());
        }
    }
}
