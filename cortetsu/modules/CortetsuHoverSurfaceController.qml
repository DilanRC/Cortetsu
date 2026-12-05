pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    visible: false

    property int openDelay: 120
    property int closeDelay: 240
    property bool triggerHovered: false
    readonly property bool popupHovered: CortetsuShellState.attachedPopupHoverOwner !== null
    property bool pinned: false
    // The trigger the pointer entered last (a tray menu or preview name, or
    // "status" for the status island).
    property string activeTrigger: ""
    property var pendingScreen: null
    property string pendingMode: ""
    property real pendingAnchor: -1

    signal openRequested(var screen, string mode, real anchorCenter)
    signal closeRequested()

    function hasPendingPopup(): bool {
        if (!pendingScreen)
            return false;
        const popouts = CortetsuShellState.componentsFor(pendingScreen)?.popouts;
        return !!popouts && popouts.hasCurrent && popouts.bottomAttached && !popouts.closing;
    }

    // `dwell` overrides openDelay for this request: the App Rail waits
    // longer, so sweeping the pointer along the rail opens nothing.
    function request(screen, mode, anchorCenter, dwell = -1): void {
        const samePending = pendingScreen === screen
            && pendingMode === mode
            && pendingAnchor === anchorCenter;
        const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
        const sameCurrent = popouts?.hasCurrent
            && popouts.bottomAttached
            && popouts.currentName === mode;
        pendingScreen = screen;
        pendingMode = mode;
        pendingAnchor = anchorCenter;
        closeTimer.stop();
        // Modes are unique per control, so the same mode is the same popup;
        // keep it where the trigger is now in case the hub reflowed.
        if (sameCurrent) {
            openTimer.stop();
            popouts.cancelClose();
            if (anchorCenter >= 0)
                popouts.bottomAnchorCenter = anchorCenter;
            return;
        }
        // Crossing adjacent controls keeps the original dwell. A real mode
        // change while a popup is open gets a bounded handoff delay.
        if (openTimer.running || (samePending && hasPendingPopup()))
            return;
        openTimer.interval = dwell >= 0 ? dwell : root.openDelay;
        openTimer.restart();
    }

    function cancelPending(): void {
        openTimer.stop();
        closeTimer.stop();
        pendingScreen = null;
        pendingMode = "";
        pendingAnchor = -1;
        triggerHovered = false;
    }

    function enterTrigger(trigger = ""): void {
        activeTrigger = trigger;
        triggerHovered = true;
        closeTimer.stop();
    }

    // Qt hands the next trigger its `entered` before the last one gets its
    // `exited`, so moving between two icons (or from the status island to a
    // tray icon) enters the new trigger first. A leave from any other trigger
    // than the last one entered is that late exit: it must not cancel the new
    // dwell (it closed the menu instead of switching it).
    function leaveTrigger(trigger = ""): void {
        if (trigger !== activeTrigger)
            return;
        triggerHovered = false;
        // A dwell that never completed must not flash a popup after the pointer
        // has already left the status icon.
        // Popup ownership only protects an already-open surface. It must never
        // allow a stale trigger dwell to fire after the pointer left the icon.
        openTimer.stop();
        scheduleClose();
    }

    function enterPopup(): void {
        CortetsuShellState.enterAttachedPopup(root);
    }

    function leavePopup(): void {
        CortetsuShellState.leaveAttachedPopup(root);
    }

    function scheduleClose(): void {
        if (!pinned && !triggerHovered && !popupHovered)
            closeTimer.restart();
    }

    function pin(): void {
        pinned = true;
        closeTimer.stop();
    }

    function unpin(): void {
        pinned = false;
        scheduleClose();
    }

    onPopupHoveredChanged: {
        if (popupHovered)
            closeTimer.stop();
        else
            scheduleClose();
    }

    Timer {
        id: openTimer
        interval: root.openDelay
        repeat: false
        onTriggered: {
            if (root.pendingScreen && root.pendingMode.length > 0)
                root.openRequested(root.pendingScreen, root.pendingMode, root.pendingAnchor);
        }
    }

    Timer {
        id: closeTimer
        interval: root.closeDelay
        repeat: false
        onTriggered: if (!root.pinned && !root.triggerHovered && !root.popupHovered)
            root.closeRequested()
    }
}
