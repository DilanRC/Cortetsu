pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"
import "../CortetsuOverlayPolicy.js" as OverlayPolicy

// The display manager lives in Settings → Sistema → Pantalla. This keeps the
// "displayManager" surface (SUPER+SHIFT+O, `qs ipc call display`, the launcher)
// working: opening it opens Settings on that page on the same screen.
Item {
    id: root

    required property ShellScreen screen
    required property var screenState

    readonly property bool shouldBeActive: screenState?.cortetsuState?.displayManager ?? false

    visible: false

    onShouldBeActiveChanged: {
        if (!shouldBeActive)
            return;
        SettingsController.select("display");
        // The flag goes down after this change, not inside it: there Qt sees a
        // binding loop, shouldBeActive stays true and the next request is lost.
        Qt.callLater(() => {
            root.screenState.cortetsuState?.setRetained("displayManager", false);
            OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, "settings");
        });
    }
}
