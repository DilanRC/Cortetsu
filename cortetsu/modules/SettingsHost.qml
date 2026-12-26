pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../components"
import "../services"
import "."
import "settings"
import "../theme"

// Settings is a normal desktop window. FloatingWindow gives it real compositor
// state: it can be moved, tiled, resized and fullscreened.
Scope {
    readonly property var windows: windowVariants.instances

    Variants {
        id: windowVariants
        model: CortetsuScreens.screens

        FloatingWindow {
            id: window
            required property ShellScreen modelData
            readonly property var screenState: CortetsuShellState.forScreen(modelData)
            readonly property bool requestedOpen: screenState?.settings ?? false
            property bool nativeClosePending: false

            // Creating content and mapping a native window emit signals
            // synchronously. Run both after the state binding has returned,
            // and read the current intent so queued opens cannot become stale.
            function applyOpenState(): void {
                if (nativeClosePending) {
                    nativeClosePending = false;
                    window.visible = false;
                }
                if (requestedOpen) {
                    contentLoader.active = true;
                    window.visible = requestedOpen;
                    if (!requestedOpen) {
                        window.visible = false;
                        contentLoader.active = false;
                    }
                } else {
                    // Even after a WM close, set false to reset Quickshell's
                    // separate requested visibility before the next open.
                    window.visible = false;
                    contentLoader.active = false;
                }
            }
            onRequestedOpenChanged: Qt.callLater(window.applyOpenState)
            Component.onCompleted: Qt.callLater(window.applyOpenState)

            Connections {
                target: CortetsuShellState
                function onWindowRequested(surface: string): void {
                    if (surface === "settings" && window.requestedOpen)
                        CortetsuHypr.focusWindow(CortetsuHypr.toplevels.values.find(client => client.title === window.title)?.address ?? "");
                }
            }

            screen: modelData
            visible: false
            // Native WM closes must update the same state that opens Settings.
            onClosed: {
                nativeClosePending = true;
                if (screenState) screenState.settings = false;
                Qt.callLater(window.applyOpenState);
            }
            title: qsTr("Ajustes de Cortetsu")
            color: "transparent"
            surfaceFormat.opaque: false
            // The preferred size, capped to the screen's logical size (what
            // modelData.width/height report: physical / scale) less a margin
            // for the bar and Hub. A fixed 1368x900 overflowed a 1536x864
            // output (1920x1080 at 1.25). The minimum is capped too, so a very
            // small logical screen still wins over it.
            // modelData goes null for a moment while its screen is unplugged.
            readonly property int screenMargin: 48
            implicitWidth: Math.min(1368, Math.max(1, (modelData?.width ?? 1368 + 2 * screenMargin) - 2 * screenMargin))
            implicitHeight: Math.min(900, Math.max(1, (modelData?.height ?? 900 + 2 * screenMargin) - 2 * screenMargin))
            minimumSize.width: Math.min(880, implicitWidth)
            minimumSize.height: Math.min(620, implicitHeight)

            CortetsuInkPanel {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusSurface

                // The content exists only while the window is open: a closed
                // Settings holds no pages, bindings or processes.
                Loader {
                    id: contentLoader
                    objectName: "settingsContentLoader"
                    // Content reaches the frame: its sidebar and its page
                    // are two grounds of one sheet, not a panel in a panel.
                    anchors.fill: parent
                    active: false
                    focus: true
                    // By URL: compiled when it first opens, or by WarmUp once the shell is up.
                    Component.onCompleted: setSource(Qt.resolvedUrl("settings/Content.qml"), {
                        screenState: Qt.binding(() => window.screenState),
                        screen: window.modelData,
                        controller: SettingsController
                    })
                    onLoaded: {
                        const loaded = item;
                        Qt.callLater(() => {
                            if (window.requestedOpen && contentLoader.active && contentLoader.item === loaded && window.visible)
                                loaded.open();
                        });
                    }
                }
            }
        }
    }
}
