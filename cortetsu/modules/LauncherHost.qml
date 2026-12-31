pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components/containers"
import "../services"
import "."
import "drawers"
import "CortetsuOverlayPolicy.js" as SurfacePolicy
import "launcher"
import "../theme"

Scope {
    Variants {
        model: CortetsuScreens.screens
        StyledWindow {
            id: window
            required property ShellScreen modelData
            readonly property var screenState: CortetsuShellState.forScreen(modelData)
            // The drawer window opens it from the bottom edge, along this width.
            readonly property size panelSize: Qt.size(launcher.width, launcher.height)
            readonly property bool preview: SurfacePolicy.isPreview(screenState, "launcher")
            readonly property string keyboardFocusPolicyName: screenState?.launcher
                ? (preview ? "none" : "exclusive") : "none"
            screen: modelData
            name: "launcher"
            // Kept mapped while closed, empty and without input: building the
            // window again on every open took longer than drawing it. Not over
            // a fullscreen window: an idle Overlay layer keeps a game from
            // being the monitor's solitary client.
            visible: (screenState?.launcher ?? false) || !CortetsuHypr.fullscreenOn(modelData)
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            // Raised on every open, over whatever Overlay surface was mapped
            // since: a dialog that covered it would leave it the keyboard.
            WlrLayershell.layer: screenState?.launcher ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.keyboardFocus: screenState?.launcher && !preview
                ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: window.screenState?.launcher ? null : emptyRegion
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            Region { id: emptyRegion }

            // Told to CortetsuHypr.focusWindow, which waits until this window
            // has let go of the keyboard and not only asked to.
            readonly property bool holdsKeyboard: keyboardFocusPolicyName === "exclusive" || launcher.Window.active
            onHoldsKeyboardChanged: {
                if (holdsKeyboard)
                    CortetsuHypr.keyboardLayer = window;
                else if (CortetsuHypr.keyboardLayer === window)
                    CortetsuHypr.keyboardLayer = null;
            }
            Component.onDestruction: if (CortetsuHypr.keyboardLayer === window) CortetsuHypr.keyboardLayer = null

            // Same policy as the retained surfaces: a click inside this
            // window but outside the panel dismisses it.
            MouseArea {
                anchors.fill: parent
                enabled: window.screenState?.launcher ?? false
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: mouse => {
                    const inside = mouse.x >= launcher.x && mouse.x < launcher.x + launcher.width
                        && mouse.y >= launcher.y && mouse.y < launcher.y + launcher.height;
                    const hub = window.screenState?.cortetsuState?.bottomHub;
                    if (!inside && (hub?.launcherButtonContains(mouse.x, mouse.y) ?? false))
                        hub.activateLauncher();
                    else if (!inside)
                        SurfacePolicy.closeOn(window.screenState, "launcher");
                }
            }

            Content {
                id: launcher
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                visible: window.screenState?.launcher ?? false
                screenState: window.screenState
                panels: null
                maxHeight: parent.height * 0.72

                // The launcher belongs to no edge, so it pops in place: a fade
                // with a short scale from its centre, both on the same token
                // so they land together. It is the key pressed most often, so
                // it takes the shortest one, and it closes at once.
                transformOrigin: Item.Center
                ParallelAnimation {
                    id: openFade
                    NumberAnimation {
                        target: launcher; property: "opacity"; from: 0; to: 1
                        duration: CortetsuDesign.motionInstantMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: CortetsuDesign.easeOut
                    }
                    NumberAnimation {
                        target: launcher; property: "scale"; from: 0.95; to: 1
                        duration: CortetsuDesign.motionInstantMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: CortetsuDesign.easeOut
                    }
                }
            }
            HoverPreviewTracker {
                hostWindow: window
                screen: window.modelData
                screenState: window.screenState
                surface: "launcher"
                panel: launcher
                previewTriggerContains: (x, y) => CortetsuShellState.componentsFor(window.modelData)
                    ?.interactionWrapper?.previewTriggerContains("launcher", x, y) ?? false
                additionalTriggerContains: (x, y) => window.screenState?.cortetsuState?.bottomHub
                    ?.launcherButtonContains(x, y) ?? false
            }
            Connections {
                target: window.screenState
                function onLauncherChanged(): void {
                    if (!window.screenState.launcher)
                        return;
                    if (window.preview)
                        return;
                    window.focusExplicitLauncherLater();
                }
            }
            Connections {
                target: window.screenState?.cortetsuState ?? null
                function onOpenCausesChanged(): void {
                    if (window.screenState?.launcher && !window.preview)
                        window.focusExplicitLauncherLater();
                }
            }
            function focusExplicitLauncherLater(): void {
                Qt.callLater(() => {
                    if (!window.screenState?.launcher || window.preview)
                        return;
                    // Whatever path opened it (shortcut, IPC, hover, showall),
                    // no other screen keeps a launcher holding the keyboard.
                    CortetsuShellState.closeLaunchers(window.screenState);
                    openFade.restart();
                    launcher.focusSearch();
                });
            }
            Binding {
                target: window.screenState?.cortetsuState ?? null
                property: "launcherWindow"
                value: window
                when: !!window.screenState?.cortetsuState
            }
            Shortcut {
                sequence: "Escape"
                enabled: window.screenState?.launcher ?? false
                onActivated: SurfacePolicy.closeOn(window.screenState, "launcher")
            }
        }
    }
}
