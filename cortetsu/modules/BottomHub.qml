pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import "../components/containers"
import "../services"
import "../utils"
import "launcher/services"
import "BottomHubResolver.js" as BottomHubResolver
import "BottomHubTray.js" as BottomHubTray
import "HubAnchor.js" as HubAnchor
import "WindowPreview.js" as WindowPreview
import "CortetsuOverlayPolicy.js" as OverlayPolicy
import "OverlayPolicy.js" as Exclusion

Scope {
    id: hubRoot

    CortetsuBottomHubVisibility {
        id: visibility
        autoHideEnabled: CortetsuConfig.bar.showOnHover
    }

    readonly property bool shown: visibility.shown

    CortetsuHoverSurfaceController {
        id: hoverSurfaceController

        onOpenRequested: (screen, mode, anchorCenter) =>
            hubRoot.openAttachedControlNow(screen, mode, anchorCenter)
        onCloseRequested: hubRoot.closeAllPopouts(true)
    }

    Connections {
        target: CortetsuConfig.bar.popouts

        function onStatusIconsChanged(): void {
            if (!CortetsuConfig.bar.popouts.statusIcons) {
                hoverSurfaceController.cancelPending();
                hubRoot.releaseAllPopouts();
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 500
        repeat: false
        onTriggered: visibility.setShown(false)
    }

    function closeAllLaunchers(): void {
        CortetsuShellState.closeLaunchers(null);
    }

    function closeAllPanels(): void {
        OverlayPolicy.closeExclusiveEverywhere(CortetsuShellState.allStates());
    }

    // A Bottom Hub button acts on its own screen: the surface opens there
    // (closing every exclusive surface, on any screen) unless it is open there.
    function toggleSurfaceOn(screen, flag: string): bool {
        return OverlayPolicy.toggleOn(CortetsuShellState.allStates(), CortetsuShellState.forScreen(screen), flag);
    }

    // A hover close leaves a Wi-Fi password being typed alone: the pointer
    // leaving it (for another screen, say) must not drop the typed text.
    function closeAllPopouts(hover = false): void {
        for (const screen of CortetsuScreens.screens) {
            const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
            if (popouts && !(hover && popouts.holdsKeyboard))
                popouts.close();
        }
    }

    // The pinned ones as well: where they opened from is gone.
    function releaseAllPopouts(): void {
        for (const screen of CortetsuScreens.screens)
            CortetsuShellState.componentsFor(screen)?.popouts?.release();
    }

    function setShown(value): void {
        if (value) {
            hideTimer.stop();
            visibility.setShown(true);
            return;
        }

        // Let attached popouts finish their return-to-icon animation while
        // the parent panel still owns the full screen geometry.
        hideTimer.restart();
        visibility.cancelAutoHide();
        closeAllLaunchers();
        closeAllPanels();
        closeAllPopouts();
    }

    function toggle(): void {
        setShown(!shown);
    }

    // Opening the calendar requests its sync (CalendarService).
    function openCalendarFor(screen): void {
        closeAllPopouts();
        toggleSurfaceOn(screen, "calendar");
        setShown(true);
    }

    // Notifications are a standalone surface; opening them closes every
    // exclusive surface (quick settings included) like SUPER+N does.
    // The bell's hub window is part of the drawers focus grab, so pressing it
    // does not clear the grab and close the sidebar before this toggle runs.
    function toggleSidebarFor(screen): void {
        const state = CortetsuShellState.forScreen(screen);
        if (!state)
            return;
        if (!state.sidebar)
            closeAllPopouts();
        toggleSurfaceOn(screen, "sidebar");
        setShown(true);
    }

    function toggleUtilitiesFor(screen): void {
        const state = CortetsuShellState.forScreen(screen);
        if (!state)
            return;

        closeAllPanels();
        closeAllPopouts();
        toggleSurfaceOn(screen, "osd");
        setShown(true);
    }

    function toggleDetachedControlFor(screen, mode): void {
        const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
        if (!popouts)
            return;

        closeAllLaunchers();
        closeAllPanels();

        if (popouts.isDetached && popouts.queuedMode === mode) {
            popouts.close();
            return;
        }

        popouts.detach(mode);
        setShown(true);
    }

    function openAttachedControlNow(screen, mode, anchorCenter = -1): void {
        const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
        if (!popouts)
            return;

        // An attached popout follows the pointer and never takes the
        // keyboard, so it only clears its own screen: a surface opened on
        // another monitor stays open (F1a O-4).
        const state = CortetsuShellState.forScreen(screen);
        OverlayPolicy.closeExclusiveEverywhere(state ? [state] : []);
        // One attached control at a time: the hover controller is shared by
        // every screen, so entering the hub of another screen stops the close
        // that would have dismissed this one. Detached popouts and a Wi-Fi
        // password being typed (attached, but holding the keyboard) stay.
        for (const other of CortetsuScreens.screens) {
            const otherPopouts = CortetsuShellState.componentsFor(other)?.popouts;
            if (other !== screen && otherPopouts?.hasCurrent && otherPopouts.bottomAttached
                    && otherPopouts.currentName !== "wirelesspassword")
                otherPopouts.close();
        }
        // A hover over the menu a click already opened must not take its
        // keyboard away; any other popout starts without it.
        if (!popouts.hasCurrent || popouts.currentName !== mode)
            popouts.keyboardHeld = false;
        // Opened again while it is closing: it starts over (a tray menu at
        // its first level). Later in the fade Content.qml does the same.
        const reopening = popouts.closing && popouts.currentName === mode;
        popouts.cancelClose();
        if (reopening)
            popouts.current?.reset?.();
        popouts.detachedMode = "";
        popouts.hubAnchor = CortetsuConfig.bottomHub.anchorFor(screen.name);
        popouts.bottomAnchorCenter = anchorCenter;
        popouts.bottomAttached = true;
        popouts.currentName = mode;
        popouts.hasCurrent = true;
        setShown(true);
    }

    // The edit mode opens over everything else.
    HubEditHost {
        id: editHost
        onBegun: {
            hoverSurfaceController.cancelPending();
            hubRoot.releaseAllPopouts();
            hubRoot.closeAllLaunchers();
            hubRoot.closeAllPanels();
        }
    }

    function showAttachedControlFor(screen, mode, anchorCenter = -1): void {
        hoverSurfaceController.request(screen, mode, anchorCenter);
    }

    // `trigger` names what the pointer is on, for leaveTrigger(): the mode
    // itself, or the island that holds several modes.
    function enterAttachedControl(screen, mode, anchorCenter = -1, dwell = -1, trigger = mode): void {
        hoverSurfaceController.enterTrigger(trigger);
        hoverSurfaceController.request(screen, mode, anchorCenter, dwell);
    }

    HubIpc {
        hub: hubRoot
        hover: hoverSurfaceController
        editHost: editHost
    }

    HubRevealEdges {
        enabled: visibility.autoHideEnabled
        onPointerEntered: {
            hideTimer.stop();
            visibility.pointerEntered();
        }
        onPointerExited: visibility.pointerExited()
    }

    Variants {
        model: CortetsuScreens.screens

        PanelWindow {
            id: win

            required property ShellScreen modelData

            readonly property var monitor: CortetsuScreens.monitorFor(modelData)
            readonly property var hubView: bottomHubView
            readonly property var screenState: CortetsuShellState.forScreen(modelData)
            readonly property var cortetsuState: screenState?.cortetsuState
            readonly property bool hubShown: hubRoot.shown
            readonly property var hiddenParts: CortetsuConfig.forScreen(modelData, "bottomHub.hidden").split(",")
            readonly property var groupOrder: CortetsuConfig.forScreen(modelData, "bottomHub.order").split(",")
            readonly property bool revealStripVisible: visibility.autoHideEnabled && !hubRoot.shown
            readonly property string keyboardFocusPolicyName: hubRoot.shown ? "on_demand" : "none"
            readonly property string activeAddress:
                CortetsuHypr.activeToplevel?.lastIpcObject?.address ?? ""

            // A bell click opens Sidebar while the focus grab whitelists this
            // window. Keep Escape available from that keyboard target too.
            Shortcut {
                sequence: "Escape"
                enabled: win.hubShown && (win.screenState?.sidebar ?? false)
                onActivated: OverlayPolicy.closeOn(win.screenState, "sidebar")
            }

            // Attached popouts live outside the screen-state flags, so the
            // exclusivity policy closes them from here when a full surface opens.
            readonly property bool fullSurfaceOpen: Exclusion.hasCompetingPanel(screenState)
            onFullSurfaceOpenChanged: if (fullSurfaceOpen) hubRoot.closeAllPopouts()
            readonly property int hubMargin: 8
            // Where this monitor's Hub sits. An unknown or damaged value
            // reads as the bottom (HubAnchor.normalize).
            readonly property string hubAnchor: CortetsuConfig.bottomHub.anchorFor(modelData?.name ?? "")
            readonly property var hubPlace: HubAnchor.describe(hubAnchor)
            readonly property bool hubVertical: hubPlace.vertical
            readonly property int edgeMargin: 2
            // The window's origin on its screen. Layer shell centres a
            // surface along the edge it is anchored to.
            readonly property real originX: hubPlace.edge === "left" ? edgeMargin
                : hubPlace.edge === "right" ? (modelData?.width ?? 0) - edgeMargin - width
                : Math.round(((modelData?.width ?? 0) - width) / 2)
            readonly property real originY: hubPlace.edge === "top" ? edgeMargin
                : hubPlace.edge === "bottom" ? (modelData?.height ?? 0) - edgeMargin - height
                : Math.round(((modelData?.height ?? 0) - height) / 2)
            // An attached popout opens at this point along the Hub's edge,
            // in screen coordinates.
            function alongScreen(center: real): real {
                return (hubVertical ? originY + bottomHubView.y : originX + bottomHubView.x) + center;
            }
            // With auto-hide the window stays mapped while hidden, draws
            // nothing, and new anchors and size never reached the compositor:
            // the Hub came back on the old edge. Unmapped for one turn, it is
            // configured afresh.
            property bool remapping: false
            onHubAnchorChanged: {
                hubRoot.releaseAllPopouts();
                if (visibility.autoHideEnabled) {
                    remapping = true;
                    Qt.callLater(() => remapping = false);
                }
            }
            readonly property int activeWsId: CortetsuConfig.bar.workspaces.perMonitorWorkspaces
                ? monitor?.activeWorkspace?.id ?? CortetsuHypr.activeWsId
                : CortetsuHypr.activeWsId
            readonly property int workspaceCount: CortetsuConfig.forScreen(win.modelData, "workspacesShown")
            readonly property int workspaceOffset: Math.floor((activeWsId - 1) / workspaceCount) * workspaceCount
            readonly property var occupiedWorkspaceIds: CortetsuHypr.workspaces.values
                .filter(ws => ws.lastIpcObject?.windows > 0)
                .map(ws => ws.id)
            readonly property var workspaceAppIconSources: CortetsuConfig.bar.workspaces.showAppIcons
                ? BottomHubResolver.workspaceAppIcons(
                CortetsuHypr.toplevels.values,
                activeAddress,
                client => CortetsuHypr.isTaskbarToplevel(client),
                client => {
                    const window = client.lastIpcObject ?? {};
                    const entry = desktopEntryForClient(client);
                    return Icons.getAppIcon(entry?.icon || window.class || window.initialClass, "application-x-executable");
                }
            ) : ({})

            readonly property string volumeIcon: Icons.getVolumeIcon(CortetsuAudio.volume, CortetsuAudio.muted)
            readonly property string networkIcon: CortetsuNetwork.activeEthernet
                ? "cable"
                : CortetsuNetwork.connecting
                    ? "sync"
                : CortetsuNetwork.active
                    ? (CortetsuNetwork.active.strength ?? 0) >= 67 ? "wifi"
                        : (CortetsuNetwork.active.strength ?? 0) >= 34 ? "wifi_2_bar" : "wifi_1_bar"
                    : "wifi_off"
            readonly property bool networkActive: CortetsuNetwork.connecting || CortetsuNetwork.activeEthernet || !!CortetsuNetwork.active
            readonly property string networkTooltip: CortetsuNetwork.connecting
                ? qsTr("Conectando a la red")
                : CortetsuNetwork.activeEthernet
                    ? qsTr("Ethernet conectado")
                    : CortetsuNetwork.active
                        ? qsTr("%1 · señal %2% · %3").arg(CortetsuNetwork.active.ssid).arg(Math.round(CortetsuNetwork.active.strength ?? 0)).arg(Connectivity.internetLabel)
                        : qsTr("Red no disponible")
            readonly property bool bluetoothActive: Connectivity.bluetooth.connectedCount > 0
            readonly property string bluetoothIcon: bluetoothActive ? "bluetooth_connected"
                : Connectivity.bluetooth.busy ? "sync"
                : !Connectivity.bluetooth.enabled ? "bluetooth_disabled" : "bluetooth"
            readonly property bool batteryCharging: CortetsuPower.batteryState === "charging"
            readonly property string batteryIcon: CortetsuPower.hasBattery
                ? Icons.getBatteryIcon(CortetsuPower.value, batteryCharging)
                : "balance"
            readonly property bool batteryCritical: CortetsuPower.critical
            readonly property string batteryTooltip: CortetsuPower.hasBattery
                ? ({ charging: qsTr("Batería %1% · cargando"), plugged: qsTr("Batería %1% · conectada") })[CortetsuPower.batteryState]?.arg(CortetsuPower.percent)
                    ?? qsTr("Batería %1%").arg(CortetsuPower.percent)
                : qsTr("Perfil de energía")

            function desktopEntryForClient(client): var {
                return BottomHubResolver.desktopEntryForWindow(
                    client.lastIpcObject ?? {},
                    Apps.applications,
                    identity => DesktopEntries.byId(identity),
                    candidate => Strings.testRegexList(CortetsuConfig.favouriteApps, candidate.id)
                );
            }

            readonly property var dockItems: {
                const clients = CortetsuHypr.toplevels.values.filter(client => {
                    if (!CortetsuHypr.isTaskbarToplevel(client))
                        return false;

                    const clientMonitor = client.lastIpcObject?.monitor;
                    return win.monitor && clientMonitor === win.monitor.id;
                });

                const groups = BottomHubResolver.groupWindows(clients, desktopEntryForClient);

                const result = [];
                const pinnedEntries = Apps.applications.filter(entry =>
                    Strings.testRegexList(CortetsuConfig.favouriteApps, entry.id)
                );

                for (const entry of pinnedEntries) {
                    const existing = groups.get(entry.id);

                    if (existing) {
                        existing.pinned = true;
                        result.push(existing);
                        groups.delete(entry.id);
                    } else {
                        result.push({
                            key: entry.id,
                            entry: entry,
                            className: entry.startupClass ?? entry.id,
                            pinned: true,
                            windows: []
                        });
                    }
                }

                for (const group of groups.values())
                    result.push(group);

                return result;
            }

            readonly property var dockViewItems: dockItems.map(item => ({
                key: item.key,
                pinned: item.pinned,
                running: item.windows.length > 0,
                active: item.windows.some(
                    client => client.lastIpcObject?.address === activeAddress
                ),
                title: item.entry?.name ?? item.className,
                iconSource: Icons.getAppIcon(item.entry?.icon || item.className, "application-x-executable"),
                windowCount: item.windows.length
            }))

            readonly property var trayViewItems: BottomHubTray.visibleEntries(
                SystemTray.items.values,
                CortetsuConfig.hiddenTrayIcons,
                Status.Passive
            )
                .map(({ key, item }) => ({
                    key,
                    id: item.id,
                    needsAttention: item.status === Status.NeedsAttention,
                    title: BottomHubTray.tooltipFor(item),
                    iconSource: Icons.getTrayIcon(item.id, item.icon, [item.tooltipTitle, item.title]),
                    onlyMenu: item.onlyMenu,
                    hasMenu: item.hasMenu
                }))

            function dockItemForKey(key): var {
                return dockItems.find(item => item.key === key) ?? null;
            }

            function trayItemForKey(key): var {
                return BottomHubTray.itemForKey(SystemTray.items.values, key);
            }

            function togglePinned(item): void {
                const entry = item?.entry;
                if (!entry)
                    return;

                const id = entry.id;
                const apps = CortetsuConfig.favouriteApps;

                if (apps.includes(id)) {
                    CortetsuConfig.setFavouriteApps(apps.filter(app => app !== id));
                } else if (!Strings.testRegexList(apps, id)) {
                    CortetsuConfig.setFavouriteApps([...apps, id]);
                }
            }

            function focusWindowNow(client): void {
                if (!client)
                    return;

                const address = client.lastIpcObject?.address;
                if (!address)
                    return;

                if (!CortetsuHypr.toplevels.values.some(
                    candidate => candidate.lastIpcObject?.address === address
                ))
                    return;

                CortetsuHypr.focusWindow(address);
            }

            function focusWindow(client): void {
                if (!client)
                    return;

                cursorKeeper.run(client);
            }

            function closeWindow(client): void {
                if (!client)
                    return;

                const address = client.lastIpcObject?.address;
                if (!address)
                    return;

                CortetsuHypr.closeWindow(address);
            }

            function activeWindowFor(item): var {
                for (const client of item.windows) {
                    if (client.lastIpcObject?.address === activeAddress)
                        return client;
                }
                return null;
            }

            function activateItem(item): void {
                if (!item.windows.length) {
                    if (item.entry)
                        Apps.launch(item.entry);
                    return;
                }

                const active = activeWindowFor(item);

                if (!active) {
                    focusWindow(item.windows[0]);
                    return;
                }

                if (item.windows.length === 1) {
                    focusWindow(active);
                    return;
                }

                const index = item.windows.indexOf(active);
                focusWindow(item.windows[(index + 1) % item.windows.length]);
            }

            function cycleItem(item, direction): void {
                if (!item.windows.length)
                    return;

                const active = activeWindowFor(item);

                if (!active) {
                    focusWindow(item.windows[0]);
                    return;
                }

                const index = item.windows.indexOf(active);
                const count = item.windows.length;
                focusWindow(item.windows[(index + direction + count) % count]);
            }

            function activateDockKey(key): void {
                const item = dockItemForKey(key);
                if (item)
                    activateItem(item);
            }

            function cycleDockKey(key, direction): void {
                const item = dockItemForKey(key);
                if (item)
                    cycleItem(item, direction);
            }

            function closeDockKey(key): void {
                const item = dockItemForKey(key);
                if (!item)
                    return;
                const active = activeWindowFor(item);
                closeWindow(active ?? item.windows[0]);
            }

            function togglePinnedKey(key): void {
                const item = dockItemForKey(key);
                if (item)
                    togglePinned(item);
            }

            function launchDockKey(key): void {
                const entry = dockItemForKey(key)?.entry;
                if (entry)
                    Apps.launch(entry);
            }

            // An app's window preview: by hover after a longer dwell than the
            // status icons (crossing the rail opens nothing), or from the
            // keyboard, which hands it the keys typed on the icon.
            readonly property int previewDwellMs: 450
            function showAppPreview(key, centerX): void {
                if (!CortetsuConfig.bottomHub.windowPreviews || !(dockItemForKey(key)?.windows.length > 0))
                    return;
                hubRoot.enterAttachedControl(modelData, WindowPreview.popoutName(key), alongScreen(centerX), previewDwellMs);
            }

            function openAppPreview(key, centerX): void {
                if (!(dockItemForKey(key)?.windows.length > 0))
                    return;
                hubRoot.openAttachedControlNow(modelData, WindowPreview.popoutName(key), alongScreen(centerX));
                const popouts = CortetsuShellState.componentsFor(modelData)?.popouts;
                if (!popouts)
                    return;
                popouts.keyboardHeld = true;
                Qt.callLater(() => popouts.current?.selectInitial?.());
            }

            function showTrayMenu(itemKey, centerX): void {
                const item = trayItemForKey(itemKey);
                if (!item || BottomHubTray.contextAction(item) !== "menu")
                    return;
                hubRoot.enterAttachedControl(
                    modelData,
                    BottomHubTray.menuName(itemKey),
                    alongScreen(centerX)
                );
            }

            function openTrayMenu(itemKey, centerX): void {
                const item = trayItemForKey(itemKey);
                if (!item || BottomHubTray.contextAction(item) !== "menu")
                    return;
                hubRoot.openAttachedControlNow(
                    modelData,
                    BottomHubTray.menuName(itemKey),
                    alongScreen(centerX)
                );
                const popouts = CortetsuShellState.componentsFor(modelData)?.popouts;
                if (popouts)
                    popouts.keyboardHeld = true;
            }

            // The parts this screen has no room for, as rows of «Más».
            readonly property var foldedRows: {
                const rows = [];
                for (const part of bottomHubView.folded) {
                    if (part === "media")
                        rows.push({ id: "media", icon: "music_note", iconSource: "", title: bottomHubView.mediaTrack?.title ?? "", detail: bottomHubView.mediaTrack?.artist || qsTr("Reproductor") });
                    else if (part === "tray")
                        for (const item of win.trayViewItems)
                            rows.push({ id: `tray:${item.key}`, icon: "apps", iconSource: item.iconSource, title: item.title.split("\n")[0], detail: item.needsAttention ? qsTr("Pide atención") : qsTr("Bandeja") });
                    else if (part === "spaces")
                        for (let id = win.workspaceOffset + 1; id <= win.workspaceOffset + win.workspaceCount; ++id) {
                            if (id !== bottomHubView.activeWsId)
                                rows.push({ id: `space:${id}`, icon: "space_dashboard", iconSource: "", title: qsTr("Escritorio %1").arg(id), detail: bottomHubView.occupiedWorkspaceIds.includes(id) ? qsTr("Con ventanas") : qsTr("Vacío") });
                        }
                    else if (part === "controls")
                        rows.push(...[
                            [bottomHubView.audioVisible, "audio", bottomHubView.volumeIcon, qsTr("Sonido"), bottomHubView.volumeMuted ? qsTr("Silenciado") : qsTr("Volumen y dispositivos")],
                            [bottomHubView.networkVisible, "network", bottomHubView.networkIcon, qsTr("Red"), bottomHubView.networkTooltip],
                            [bottomHubView.bluetoothVisible, "bluetooth", bottomHubView.bluetoothIcon, qsTr("Bluetooth"), bottomHubView.bluetoothActive ? qsTr("Encendido") : qsTr("Apagado")],
                            [bottomHubView.batteryVisible, "battery", bottomHubView.batteryIcon, qsTr("Batería"), bottomHubView.batteryTooltip]
                        ].filter(row => row[0]).map(row => ({ id: `control:${row[1]}`, icon: row[2], iconSource: "", title: row[3], detail: row[4].split("\n")[0] })));
                    else if (part === "day")
                        rows.push({ id: "day", icon: "calendar_month", iconSource: "", title: Time.timeStr, detail: qsTr("Calendario") });
                    else
                        for (const item of win.dockViewItems)
                            rows.push({ id: `app:${item.key}`, icon: "apps", iconSource: item.iconSource, title: item.title, detail: item.running ? qsTr("Abierta") : qsTr("Fijada") });
                }
                return rows;
            }
            readonly property real moreCentre: alongScreen(bottomHubView.moreAt + bottomHubView.metrics.island / 2)
            function activateFolded(id: string): void {
                if (!foldedRows.some(row => row.id === id))
                    return;
                const key = id.slice(id.indexOf(":") + 1);
                if (id === "media") {
                    hubRoot.openAttachedControlNow(modelData, "media", moreCentre);
                } else if (id.startsWith("control:")) {
                    hubRoot.openAttachedControlNow(modelData, key, moreCentre);
                } else if (id.startsWith("tray:") && BottomHubTray.primaryAction(trayItemForKey(key)) === "menu") {
                    win.openTrayMenu(key, bottomHubView.moreAt + bottomHubView.metrics.island / 2);
                } else {
                    CortetsuShellState.componentsFor(modelData)?.popouts?.close();
                    if (id === "day")
                        hubRoot.openCalendarFor(modelData);
                    else if (id.startsWith("space:"))
                        bottomHubView.workspaceRequested(Number(key));
                    else if (id.startsWith("tray:"))
                        activateTrayItem(key);
                    else
                        activateDockKey(key);
                }
            }
            function openMore(byKeyboard: bool): void {
                hubRoot.openAttachedControlNow(modelData, "hubmore", moreCentre);
                const popouts = CortetsuShellState.componentsFor(modelData)?.popouts;
                if (!popouts)
                    return;
                popouts.keyboardHeld = true;
                if (byKeyboard)
                    Qt.callLater(() => popouts.current?.selectInitial?.());
            }

            // A tray menu opened by a click, or a window preview opened from
            // the keyboard, is driven from here: the Hub already has the
            // keyboard (OnDemand), and an attached popout's window never
            // takes it, so the keys typed on the icon are passed on to it.
            function forwardHeldKey(key, modifiers): bool {
                const popouts = CortetsuShellState.componentsFor(modelData)?.popouts;
                if (!popouts?.keyboardHeld || popouts.closing)
                    return false;
                return popouts.current?.handleKey?.(key, modifiers) ?? false;
            }

            function activateTrayItem(itemKey): void {
                const item = trayItemForKey(itemKey);
                if (!item)
                    return;
                if (BottomHubTray.primaryAction(item) === "activate")
                    item.activate();
            }

            function activateTraySecondary(itemKey): void {
                const item = trayItemForKey(itemKey);
                if (item)
                    item.secondaryActivate();
            }

            function statusButtonRect(button: Item): rect {
                if (!visible || !hubRoot.shown || !button?.visible)
                    return Qt.rect(0, 0, 0, 0);
                const p = button.mapToItem(contentItem, 0, 0);
                return Qt.rect(originX + p.x, originY + p.y, button.width, button.height);
            }

            function notificationsButtonRect(): rect { return statusButtonRect(bottomHubView.notificationsButton); }
            function batteryButtonRect(): rect { return statusButtonRect(bottomHubView.batteryControl); }

            function appButtonRect(key: string): rect {
                const button = bottomHubView.appRailItem?.buttonFor(key);
                if (!visible || !hubRoot.shown || !button?.visible)
                    return Qt.rect(0, 0, 0, 0);
                const p = button.mapToItem(contentItem, 0, 0);
                return Qt.rect(originX + p.x, originY + p.y, button.width, button.height);
            }

            function traySegmentRect(): rect {
                const tray = bottomHubView.traySegmentItem;
                if (!visible || !hubRoot.shown || !tray?.visible)
                    return Qt.rect(0, 0, 0, 0);
                const p = tray.mapToItem(contentItem, 0, 0);
                return Qt.rect(originX + p.x, originY + p.y, tray.width, tray.height);
            }

            function notificationsButtonContains(x: real, y: real): bool {
                const r = notificationsButtonRect();
                return x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height;
            }

            function launcherButtonRect(): rect {
                const button = bottomHubView.launcherButton;
                if (!visible || !hubRoot.shown || !button?.visible)
                    return Qt.rect(0, 0, 0, 0);
                const p = button.mapToItem(contentItem, 0, 0);
                return Qt.rect(originX + p.x, originY + p.y, button.width, button.height);
            }

            function launcherButtonContains(x: real, y: real): bool {
                const r = launcherButtonRect();
                return x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height;
            }

            function activateLauncher(): void {
                CortetsuShellState.toggleLauncher(win.modelData);
            }

            // What the bell does, also for a click that reached it through the scrim.
            function activateNotifications(): void {
                hubRoot.toggleSidebarFor(win.modelData);
            }

            // A screen's state goes away before its window when a monitor is
            // unplugged; null keeps Binding.target (QObject*) from receiving
            // undefined, which Qt logs as "Unable to assign".
            Binding {
                target: win.cortetsuState ?? null
                property: "bottomHub"
                value: win
                when: !!win.cortetsuState
            }

            function toggleSession(): void {
                if (!screenState)
                    return;

                if (!screenState.session)
                    hubRoot.closeAllPopouts();
                OverlayPolicy.toggleOn(CortetsuShellState.allStates(), screenState, "session");
            }

            CursorKeeper {
                id: cursorKeeper
                onReady: client => win.focusWindowNow(client)
            }

            screen: modelData
            visible: !remapping && (hubRoot.shown || toasts.visibleToasts.length > 0 || visibility.autoHideEnabled)
            color: "transparent"
            BackgroundEffect.blurRegion: GlassRegion { content: win.contentItem }

            // Only the islands, the reveal strip and the toasts take the
            // pointer. The air between two islands belongs to what is behind,
            // and so does the place of an island that is switched off.
            mask: Region {
                Region { item: hubRoot.shown && bottomHubView.islands[0].visible ? bottomHubView.islands[0] : null }
                Region { item: hubRoot.shown && bottomHubView.islands[1].visible ? bottomHubView.islands[1] : null }
                Region { item: hubRoot.shown && bottomHubView.islands[2].visible ? bottomHubView.islands[2] : null }
                Region { item: hubRoot.shown && bottomHubView.islands[3].visible ? bottomHubView.islands[3] : null }
                Region { item: hubRoot.shown && bottomHubView.islands[4].visible ? bottomHubView.islands[4] : null }
                Region { item: hubRoot.shown && bottomHubView.islands[5].visible ? bottomHubView.islands[5] : null }
                // The band is one surface: a click between two groups lands on it, not on the window below.
                Region { item: hubRoot.shown && bottomHubView.band.visible ? bottomHubView.band : null }
                Region {
                    readonly property int strip: win.revealStripVisible ? 3 : 0
                    x: win.hubPlace.edge === "right" ? win.width - strip : 0
                    y: win.hubPlace.edge === "bottom" ? win.height - strip : 0
                    width: win.hubVertical ? strip : win.revealStripVisible ? win.width : 0
                    height: win.hubVertical ? (win.revealStripVisible ? win.height : 0) : strip
                }
                Region {
                    x: toasts.x
                    y: toasts.y
                    width: toasts.width
                    height: toasts.height
                }
            }

            focusable: true
            // Keep toast-only surfaces mapped without asking the compositor for
            // keyboard focus. Keyboard navigation remains available when the
            // hub is explicitly shown.
            WlrLayershell.keyboardFocus: hubRoot.shown
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None

            anchors.top: hubPlace.edge === "top"
            anchors.bottom: hubPlace.edge === "bottom"
            anchors.left: hubPlace.edge === "left"
            anchors.right: hubPlace.edge === "right"
            margins.top: hubPlace.edge === "top" ? edgeMargin : 0
            margins.bottom: hubPlace.edge === "bottom" ? edgeMargin : 0
            margins.left: hubPlace.edge === "left" ? edgeMargin : 0
            margins.right: hubPlace.edge === "right" ? edgeMargin : 0

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "cortetsu-bottom-hub"
            // Windows stop short of the islands. The window also grows for
            // toasts, so the zone is the Hub's thickness only, not the
            // window's. The old opaque bar hid windows running under it;
            // floating islands would show them, so the edge is reserved
            // while the Hub is shown.
            exclusiveZone: hubRoot.shown ? bottomHubView.thickness + edgeMargin : 0

            // Room for the toasts beside the Hub, on its inner side.
            // A lateral Hub only widens its window while a toast shows.
            readonly property real innerRoom: Math.max(toasts.room, bottomHubView.tooltipRoom)
            implicitWidth: hubVertical
                ? bottomHubView.thickness + innerRoom
                : (modelData?.width ?? 0) - hubMargin * 2
            implicitHeight: hubVertical
                ? (modelData?.height ?? 0) - hubMargin * 2
                : bottomHubView.thickness + innerRoom

            // Where the player opens when nobody pointed at its island (IPC).
            readonly property real mediaCentre: bottomHubView.mediaLength > 0
                ? win.alongScreen(bottomHubView.mediaAt + bottomHubView.mediaLength / 2) : -1

            // The notification center opens out of the system island, so it
            // follows the Hub wherever it is moved.
            Binding {
                target: win.screenState
                property: "sidebarAlong"
                when: !!win.screenState && bottomHubView.statusLength > 0
                value: win.alongScreen(bottomHubView.statusAt + bottomHubView.statusLength / 2)
            }

            CortetsuBottomHubView {
                id: bottomHubView

                anchor: win.hubAnchor
                offset: CortetsuConfig.bottomHub.offsetFor(win.screen?.name ?? "")
                position: CortetsuConfig.bottomHub.positionFor(win.screen?.name ?? "")
                x: win.hubPlace.edge === "right" ? win.width - width : 0
                y: win.hubPlace.edge === "bottom" ? win.height - height : 0
                width: win.hubVertical ? thickness : win.width
                height: win.hubVertical ? win.height : thickness
                visible: hubRoot.shown

                launcherActive: win.screenState?.launcher ?? false
                workspaceCount: win.workspaceCount
                workspaceDisplayType: CortetsuConfig.bar.workspaces.displayType
                workspaceShowAppIcons: CortetsuConfig.bar.workspaces.showAppIcons
                workspaceMonochromeIcons: CortetsuConfig.bar.workspaces.monochromeIcons
                trayMonochromeIcons: CortetsuConfig.bar.tray.recolour
                trayMenuKeyHandler: (key, modifiers) => win.forwardHeldKey(key, modifiers)
                appPreviewKeyHandler: (key, modifiers) => win.forwardHeldKey(key, modifiers)
                openPopoutName: {
                    const popouts = CortetsuShellState.componentsFor(win.modelData)?.popouts;
                    return popouts?.hasCurrent ? popouts.currentName : "";
                }
                engagedPopout: {
                    const popouts = CortetsuShellState.componentsFor(win.modelData)?.popouts;
                    return popouts?.hasCurrent && !popouts.closing && popouts.bottomAttached ? popouts.currentName : "";
                }
                statusPanelOpen: (win.screenState?.sidebar ?? false) || (win.screenState?.session ?? false)
                    || (win.cortetsuState?.calendar ?? false)
                workspaceAppIconSources: win.workspaceAppIconSources
                workspaceOffset: win.workspaceOffset
                activeWsId: win.activeWsId
                occupiedWorkspaceIds: win.occupiedWorkspaceIds
                dockItems: win.dockViewItems
                trayItems: win.trayViewItems
                modeVisible: !win.hiddenParts.includes("mode")
                appsVisible: !win.hiddenParts.includes("apps")
                trayVisible: !win.hiddenParts.includes("tray")
                statusVisible: !win.hiddenParts.includes("status")
                mediaTrack: win.hiddenParts.includes("media") ? null : Players.track
                mediaLively: hubRoot.shown && PowerProfiles.profile !== PowerProfile.PowerSaver
                    && !Orbital.locked && !CortetsuHypr.fullscreenOn(win.modelData)
                spacing: CortetsuConfig.forScreen(win.modelData, "bottomHub.spacing")
                compact: CortetsuConfig.hubCompactOn(win.modelData)
                banded: CortetsuConfig.hubBandedOn(win.modelData)
                order: win.groupOrder

                volumeIcon: win.volumeIcon
                volumeMuted: CortetsuAudio.muted
                networkIcon: win.networkIcon
                networkTooltip: win.networkTooltip
                networkActive: win.networkActive
                bluetoothIcon: win.bluetoothIcon
                bluetoothActive: win.bluetoothActive
                batteryIcon: win.batteryIcon
                batteryLevel: CortetsuPower.hasBattery ? CortetsuPower.value : -1
                batteryState: CortetsuPower.batteryState
                networkTrack: !CortetsuNetwork.activeEthernet && !CortetsuNetwork.connecting && CortetsuNetwork.active ? "wifi" : ""
                batteryCritical: win.batteryCritical
                batteryTooltip: win.batteryTooltip
                audioVisible: CortetsuConfig.bottomHub.statusCluster.audio
                networkVisible: CortetsuConfig.bottomHub.statusCluster.network
                bluetoothVisible: CortetsuConfig.bottomHub.statusCluster.bluetooth
                batteryVisible: CortetsuConfig.bottomHub.statusCluster.battery
                statusPopoutsEnabled: CortetsuConfig.bar.popouts.statusIcons
                notificationCount: CortetsuNotifications.count
                sidebarActive: win.screenState?.sidebar ?? false
                recordingActive: CortetsuRecorder.running
                microphoneActive: CortetsuAudio.microphoneInUse
                microphoneMuted: CortetsuAudio.sourceMuted
                microphoneUsers: CortetsuAudio.microphoneUserNames
                waiting: WaitingAgents.summary
                dndActive: CortetsuNotifications.dnd
                idleInhibited: CortetsuIdleInhibitor.enabled
                now: Time.date
                sessionActive: win.screenState?.session ?? false

                onLauncherRequested: CortetsuShellState.toggleLauncher(win.modelData)
                onWorkspaceRequested: workspaceId => CortetsuHypr.focusWorkspace(workspaceId)
                onAppActivateRequested: key => win.activateDockKey(key)
                onAppTogglePinnedRequested: key => win.togglePinnedKey(key)
                onAppCloseRequested: key => win.closeDockKey(key)
                onAppCycleRequested: (key, direction) => win.cycleDockKey(key, direction)
                onAppPreviewHoverRequested: (key, centerX) => win.showAppPreview(key, centerX)
                onAppPreviewHoverEnded: key => hoverSurfaceController.leaveTrigger(WindowPreview.popoutName(key))
                onAppPreviewRequested: (key, centerX) => win.openAppPreview(key, centerX)
                onTrayHoverRequested: (itemKey, centerX) => win.showTrayMenu(itemKey, centerX)
                // Without it a tray menu opened by hover stayed open after the
                // pointer left the icon for anywhere but the menu itself.
                onTrayHoverEnded: itemKey => hoverSurfaceController.leaveTrigger(BottomHubTray.menuName(itemKey))
                onTrayActivateRequested: itemKey => win.activateTrayItem(itemKey)
                onTraySecondaryActivateRequested: itemKey => win.activateTraySecondary(itemKey)
                onWorkspaceWheel: step => CortetsuHypr.focusWorkspace(step > 0 ? "+1" : "-1")
                onTraySecondaryRequested: (itemKey, centerX) => win.openTrayMenu(itemKey, centerX)
                onAttachedControlRequested: (mode, centerX) => hubRoot.showAttachedControlFor(
                    win.modelData,
                    mode,
                    win.alongScreen(centerX)
                )
                onAttachedControlEntered: (mode, centerX) => hubRoot.enterAttachedControl(
                    win.modelData,
                    mode,
                    win.alongScreen(centerX),
                    -1,
                    "status"
                )
                onSystemControlsEntered: hoverSurfaceController.enterTrigger("status")
                onSystemControlsExited: hoverSurfaceController.leaveTrigger("status")
                onDetachedControlRequested: mode => hubRoot.toggleDetachedControlFor(win.modelData, mode)
                onVolumeMuteRequested: {
                    if (CortetsuAudio.sink?.audio)
                        CortetsuAudio.sink.audio.muted = !CortetsuAudio.sink.audio.muted;
                }
                onVolumeWheel: delta => {
                    if (!CortetsuConfig.bar.scrollActions.volume)
                        return;
                    if (delta > 0)
                        CortetsuAudio.incrementVolume();
                    else if (delta < 0)
                        CortetsuAudio.decrementVolume();
                }
                onNotificationsRequested: hubRoot.toggleSidebarFor(win.modelData)
                onStopRecordingRequested: CortetsuRecorder.stop()
                onToggleDndRequested: CortetsuNotifications.toggleDnd()
                onToggleMicrophoneRequested: CortetsuAudio.toggleSourceMuted()
                onWaitingRequested: WaitingAgents.go()
                onToggleIdleInhibitorRequested: CortetsuIdleInhibitor.enabled = !CortetsuIdleInhibitor.enabled
                onCalendarRequested: hubRoot.openCalendarFor(win.modelData)
                onSessionRequested: win.toggleSession()
                onMediaToggleRequested: Players.active?.togglePlaying()
                onMediaStepRequested: direction => direction > 0 ? Players.active?.next() : Players.active?.previous()
                onMediaOpenRequested: centerX => hubRoot.showAttachedControlFor(win.modelData, "media", win.alongScreen(centerX))
                onMediaHoverRequested: centerX => {
                    hoverSurfaceController.enterTrigger("media");
                    if (CortetsuConfig.bar.popouts.statusIcons)
                        hubRoot.enterAttachedControl(win.modelData, "media", win.alongScreen(centerX), 350);
                }
                onMediaHoverEnded: hoverSurfaceController.leaveTrigger("media")
                moreKeyHandler: (key, modifiers) => win.forwardHeldKey(key, modifiers)
                onMoreRequested: (centerX, byKeyboard) => win.openMore(byKeyboard)
                onMoreHoverRequested: hubRoot.enterAttachedControl(win.modelData, "hubmore", win.moreCentre)
                onMoreHoverEnded: hoverSurfaceController.leaveTrigger("hubmore")
            }

            CortetsuBottomHubHoverTarget {
                anchors.fill: parent
                enabled: visibility.autoHideEnabled
                onPointerEntered: {
                    hideTimer.stop();
                    visibility.pointerEntered();
                }
                onPointerExited: visibility.pointerExited()
            }

            HubToasts {
                id: toasts
                edge: win.hubPlace.edge
                hubView: bottomHubView
                areaWidth: win.width
                areaHeight: win.height
                output: win.modelData
                onFocusRequested: hubRoot.setShown(true)
            }
        }
    }
}
