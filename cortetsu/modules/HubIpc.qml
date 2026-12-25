pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../services"
import "../utils"
import "HubAnchor.js" as HubAnchor
import "WindowPreview.js" as WindowPreview

// The Hub's IPC: `bottomHub` and the older `customDock`. It holds no state;
// every call goes to the controller (BottomHub.qml) or to a screen's Hub
// window through its screen state.
Scope {
    // BottomHub.qml's root: visibility and the actions of a Hub button.
    required property var hub
    required property CortetsuHoverSurfaceController hover
    required property HubEditHost editHost

    IpcHandler {
        target: "bottomHub"

        function toggle(): void { hub.toggle(); }
        function show(): void { hub.setShown(true); }
        function hide(): void { hub.setShown(false); }
        function isShown(): bool { return hub.shown; }
        // The same changes as Ajustes → Hub, for scripted QA: "" is every
        // monitor without its own anchor.
        // Read-only: each tray item's id, the icon Quickshell hands over and
        // the one the Hub draws, for diagnosing a broken tray icon.
        function trayIcons(): string {
            return JSON.stringify(SystemTray.items.values.map(item => ({ id: item.id, title: item.tooltipTitle || item.title,
                icon: String(item.icon), shown: Icons.getTrayIcon(item.id, item.icon, [item.tooltipTitle, item.title]) })));
        }
        function setAnchor(monitor: string, id: string): void { CortetsuConfig.bottomHub.setAnchor(monitor, id); }
        function setOffset(monitor: string, px: int): void { CortetsuConfig.bottomHub.setOffset(monitor, px); }
        // Read-only: the bell of the focused screen in layout coordinates
        // ("x y width height"), so pointer tests click it like a person.
        function notificationsButton(): string {
            const state = CortetsuShellState.forActive();
            const r = state?.cortetsuState?.bottomHub?.notificationsButtonRect();
            if (!r || r.width <= 0)
                return "";
            return `${state.modelData.x + r.x} ${state.modelData.y + r.y} ${r.width} ${r.height}`;
        }
        function batteryButton(): string {
            const state = CortetsuShellState.forActive();
            const r = state?.cortetsuState?.bottomHub?.batteryButtonRect();
            if (!r || r.width <= 0)
                return "";
            return `${state.modelData.x + r.x} ${state.modelData.y + r.y} ${r.width} ${r.height}`;
        }
        // Read-only: the tray segment of the focused screen, same format.
        function trayButton(): string {
            const state = CortetsuShellState.forActive();
            const r = state?.cortetsuState?.bottomHub?.traySegmentRect();
            if (!r || r.width <= 0)
                return "";
            return `${state.modelData.x + r.x} ${state.modelData.y + r.y} ${r.width} ${r.height}`;
        }
        // Read-only: the App Rail of the focused screen, as
        // [{key, running, windows, pinned}], and one icon's rect.
        function apps(): string {
            const view = CortetsuShellState.forActive()?.cortetsuState?.bottomHub;
            return JSON.stringify((view?.dockViewItems ?? []).map(item => ({ key: item.key, running: item.running,
                windows: item.windowCount, pinned: item.pinned })));
        }
        function appButton(key: string): string {
            const state = CortetsuShellState.forActive();
            const r = state?.cortetsuState?.bottomHub?.appButtonRect(key);
            if (!r || r.width <= 0)
                return "";
            return `${state.modelData.x + r.x} ${state.modelData.y + r.y} ${r.width} ${r.height}`;
        }
        // Read-only runtime evidence for focus, lifetime and monitor ownership.
        function inspect(): string {
            return JSON.stringify(CortetsuScreens.screens.map(screen => {
                const state = CortetsuShellState.forScreen(screen);
                const panels = CortetsuShellState.componentsFor(screen);
                const popup = panels?.popouts;
                const trayLoader = popup?.content?.item?.currentPopout ?? null;
                const trayMenu = popup?.current ?? null;
                const popupWindow = panels?.popoutsWrapper ?? null;
                return { screen: screen.name, launcher: state?.launcher ?? false,
                    utilities: false, sidebar: state?.sidebar ?? false,
                    popup: popup?.currentName ?? "", open: popup?.hasCurrent ?? false,
                    closing: popup?.closing ?? false, detached: popup?.detachedMode ?? "",
                    anchor: popup?.bottomAnchorCenter ?? -1, focus: popup?.activeFocus ?? false,
                    keyboardHeld: popup?.keyboardHeld ?? false,
                    engaged: (state?.cortetsuState?.bottomHub?.hubView?.islands ?? []).map(island => island.engaged),
                    preview: { app: WindowPreview.appKeyOf(popup?.currentName ?? ""),
                        cards: popup?.current?.cardCount ?? 0, selected: popup?.current?.selected ?? -1 },
                    hubAnchor: CortetsuConfig.bottomHub.anchorFor(screen.name),
                    // What the Hub takes from its edge (the density, Settings → Hub).
                    thickness: state?.cortetsuState?.bottomHub?.hubView?.thickness ?? 0,
                    banded: state?.cortetsuState?.bottomHub?.hubView?.banded ?? false,
                    popupRect: popupWindow ? [popupWindow.x + (panels?.x ?? 0), popupWindow.y + (panels?.y ?? 0),
                        popupWindow.width, popupWindow.height] : [],
                    tray: { itemKey: trayLoader?.modelData?.key ?? null,
                        popupName: trayLoader?.name ?? null,
                        shouldBeActive: trayLoader?.shouldBeActive ?? false,
                        loaderActive: trayLoader?.active ?? false,
                        menuHandle: !!trayLoader?.menuHandle,
                        stackDepth: trayMenu?.menuDepth ?? 0,
                        focusedRow: trayMenu?.focusedRow ?? -1,
                        markedRow: trayMenu?.markedRow?.() ?? -1,
                        toggles: trayMenu?.rowToggles?.() ?? [],
                        menuContentHeight: trayMenu?.menuContentHeight ?? 0,
                        menuHeight: trayMenu?.implicitHeight ?? 0,
                        popupY: popupWindow?.y ?? 0,
                        popupHeight: popupWindow?.height ?? 0,
                        screenHeight: screen.height ?? 0 } };
            }));
        }
        function launcher(): void {
            const state = CortetsuShellState.forActive();
            if (!state)
                return;
            hub.toggleLauncherFor(state.modelData);
        }
        // Where the Hub sits. `monitor` is an output name, or "" for every
        // monitor without an anchor of its own. Also the way back from a
        // Hub that ended up somewhere unusable:
        //   qs ipc call bottomHub -- anchor "" bottom-center
        function anchor(monitor: string, id: string): bool {
            if (!HubAnchor.valid(id))
                return false;
            CortetsuConfig.bottomHub.setAnchor(monitor, id);
            return true;
        }
        function clearAnchor(monitor: string): void {
            CortetsuConfig.bottomHub.clearAnchor(monitor);
        }
        // The edit mode. `monitor` "" edits the focused one.
        function editMode(monitor: string): bool {
            return HubEditState.begin(monitor.length > 0 ? monitor : (CortetsuShellState.forActive()?.modelData?.name ?? ""));
        }
        function editTarget(id: string): bool {
            HubEditState.target(id);
            return HubEditState.active && HubEditState.pending === id;
        }
        function editSave(): bool { return HubEditState.save(); }
        function editCancel(): void { HubEditState.cancel(); }
        // Read-only: the edit mode's state and the dragged shape in layout
        // coordinates ("monitor pending x y width height"), "" while closed.
        function editState(): string {
            const screen = editHost.screen;
            const ghost = editHost.window?.ghostRect;
            if (!HubEditState.active || !screen || !ghost)
                return "";
            return `${HubEditState.monitor} ${HubEditState.pending} ${screen.x + ghost.x} ${screen.y + ghost.y} ${ghost.width} ${ghost.height}`;
        }
        function anchors(): string {
            const out = {};
            for (const screen of CortetsuScreens.screens)
                out[screen.name] = CortetsuConfig.bottomHub.anchorFor(screen.name);
            return JSON.stringify(out);
        }
        // Same fullscreen guard as SUPER+N and `drawers toggle`: these do not
        // open over a fullscreen window; closing still works.
        function notifications(): void {
            const state = CortetsuShellState.forActive();
            if (CortetsuHypr.focusedFullscreen && !state?.sidebar)
                return;
            hub.toggleSidebarFor(state?.modelData);
        }
        function quickSettings(): void {
            const state = CortetsuShellState.forActive();
            if (CortetsuHypr.focusedFullscreen && !state?.osd)
                return;
            hub.toggleUtilitiesFor(state?.modelData);
        }
        function control(mode: string): bool {
            const allowed = ["activewindow", "audio", "media", "network", "bluetooth", "battery", "kblayout", "lockstatus", "winfo"];
            const screen = CortetsuShellState.forActive()?.modelData;
            if (!screen || !allowed.includes(mode))
                return false;
            const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
            if (!popouts)
                return false;
            if (mode === "winfo") {
                hub.toggleDetachedControlFor(screen, mode);
                return true;
            }
            if (mode === "media" && !Players.active)
                return false;
            // A second call with the same mode closes it, and a popup opened
            // here never stays behind on another monitor.
            const wasOpen = popouts.hasCurrent && !popouts.closing && !popouts.isDetached
                && popouts.currentName === mode;
            hub.closeAllPopouts();
            // A hidden Hub has no island to anchor to.
            if (!wasOpen && mode === "media")
                hub.setShown(true);
            if (!wasOpen)
                hub.showAttachedControlFor(screen, mode, mode === "media"
                    ? CortetsuShellState.forActive()?.cortetsuState?.bottomHub?.mediaCentre ?? -1 : -1);
            return true;
        }
        function closeControl(): void {
            hover.cancelPending();
            hub.closeAllPopouts();
        }
        function detachedControl(mode: string): bool {
            const allowed = ["activewindow", "audio", "network", "bluetooth", "battery", "kblayout", "lockstatus", "winfo"];
            const screen = CortetsuShellState.forActive()?.modelData;
            if (!screen || !allowed.includes(mode))
                return false;
            const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
            if (!popouts)
                return false;
            hub.toggleDetachedControlFor(screen, mode);
            return true;
        }
    }

    // Compatibility with the existing SUPER+D binding and helper scripts.
    IpcHandler {
        target: "customDock"

        function toggle(): void { hub.toggle(); }
        function show(): void { hub.setShown(true); }
        function hide(): void { hub.setShown(false); }
        function isShown(): bool { return hub.shown; }
        function launcher(): void {
            const state = CortetsuShellState.forActive();
            if (!state)
                return;
            hub.toggleLauncherFor(state.modelData);
        }
        // Opens the launcher in emoji mode, or closes it like launcher().
        function emoji(): void {
            const state = CortetsuShellState.forActive();
            if (!state)
                return;
            if (!CortetsuShellState.launcherOpenAnywhere())
                CortetsuShellState.launcherQuery = `${CortetsuConfig.actionPrefix}emoji `;
            hub.toggleLauncherFor(state.modelData);
            // A launcher that did not open must not start in emoji mode later.
            if (!state.launcher)
                CortetsuShellState.launcherQuery = "";
        }
    }
}
