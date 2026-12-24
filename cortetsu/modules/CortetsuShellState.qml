pragma Singleton

import QtQml
import "CortetsuOverlayPolicy.js" as OverlayPolicy

QtObject {
    property var states: []
    property var components: []
    property var attachedPopupHoverOwner: null
    property bool screenshotActive: false
    // Text the launcher starts with the next time it opens (the emoji mode).
    property string launcherQuery: ""
    // Page the Hardware Center shows (hardware/Navigation.js indices).
    property int hardwarePage: 0
    // Integrations Center: the way back it keeps while closed (places and their
    // filters, no data), the place something asked for, and where it is now.
    property var centerHistory: null
    property var centerWanted: null
    property string centerPlace: ""
    // The one way in with a destination: launcher, notifications, Calendar, IPC.
    function openCenter(ref: var): bool {
        centerWanted = ref;
        return OverlayPolicy.open(allStates(), forActive(), "center");
    }

    function registerState(screen, state): void {
        states = states.filter(entry => entry.screen !== screen).concat([{ screen, state }]);
    }

    function unregisterState(screen, state): void {
        states = states.filter(entry => entry.screen !== screen || entry.state !== state);
    }

    // Each screen's Overview content, for `qs ipc call overview inspect`.
    property var overviews: []
    function registerOverview(screen, content): void {
        overviews = overviews.filter(entry => entry.screen !== screen).concat([{ screen, content }]);
    }
    function unregisterOverview(screen, content): void {
        overviews = overviews.filter(entry => entry.screen !== screen || entry.content !== content);
    }

    function registerComponents(screen, component): void {
        components = components.filter(entry => entry.screen !== screen).concat([{ screen, component }]);
    }

    function unregisterComponents(screen, component): void {
        components = components.filter(entry => entry.screen !== screen || entry.component !== component);
    }

    function enterAttachedPopup(owner): void {
        attachedPopupHoverOwner = owner;
    }

    function leaveAttachedPopup(owner): void {
        if (attachedPopupHoverOwner === owner)
            attachedPopupHoverOwner = null;
    }

    // Every screen's state, the `states` argument of CortetsuOverlayPolicy.
    function allStates(): var {
        return states.map(entry => entry.state).filter(state => !!state);
    }

    function forScreen(screen): var {
        if (!screen)
            return null;
        return states.find(entry => entry.screen === screen)?.state ?? null;
    }

    // The launcher is one effective state across screens: at most one screen
    // has it open, and a toggle closes it wherever it is. Resolving the
    // screen from the focused monitor alone moved the launcher to the
    // pointer's monitor instead of closing it.
    function launcherOpenAnywhere(): bool {
        return states.some(entry => !!entry.state?.launcher);
    }

    function closeLaunchers(except): void {
        for (const entry of states)
            if (entry.state && entry.state !== except)
                entry.state.launcher = false;
    }

    function anySidebarOpen(): bool {
        return states.some(entry => !!entry.state?.sidebar);
    }

    function forActive(): var {
        const monitor = CortetsuHypr.focusedMonitor;
        if (!monitor)
            return null;
        return states.find(entry => CortetsuHypr.monitorFor(entry.screen) === monitor)?.state ?? null;
    }

    // The screen the focused monitor shows, or null.
    function activeScreen(): var {
        const state = forActive();
        return state ? (states.find(entry => entry.state === state)?.screen ?? null) : null;
    }

    // The kinds the mini OSD reads (osd/MiniReading.qml).
    readonly property var miniOsdKinds: ["volume", "brightness", "microphone", "profile", "media"]

    // Shows the current reading of `kind` on the focused screen as if it had
    // just changed, without changing it; false when it cannot show (an open
    // control center, a fullscreen window, no focused screen), as for a real
    // change. Settings («Probar») and the `miniOsd` IPC both go through here.
    function previewMiniOsd(kind: string): bool {
        const panels = componentsFor(activeScreen());
        if (!panels || miniOsdKinds.indexOf(kind) < 0)
            return false;
        panels.osd.showMini(kind);
        return panels.osd.miniShown;
    }

    function miniOsdShown(): bool {
        return !!componentsFor(activeScreen())?.osd.miniShown;
    }

    function componentsFor(screen): var {
        return components.find(entry => entry.screen === screen)?.component ?? null;
    }
}
