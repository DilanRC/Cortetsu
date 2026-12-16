pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuOverlayPolicy.js" as OverlayPolicy

// Shortcuts to the palette and the notifications of the widget's monitor.
RowLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: quickActions
    readonly property var screen: Quickshell.screens.find(item => item.name === DesktopWidgets.ownerScreen(widget.item))
    readonly property var state: screen ? CortetsuShellState.forScreen(screen) : null

    CortetsuButton {
        compact: true
        disabled: widget.editing
        label: qsTr("Paleta")
        icon: "terminal"
        onClicked: {
            if (!quickActions.state)
                return;
            CortetsuShellState.launcherQuery = `${CortetsuConfig.actionPrefix}paleta `;
            OverlayPolicy.open(CortetsuShellState.allStates(), quickActions.state, "launcher");
        }
    }
    CortetsuButton {
        compact: true
        disabled: widget.editing
        label: qsTr("Avisos")
        icon: "notifications"
        onClicked: {
            if (quickActions.state)
                OverlayPolicy.open(CortetsuShellState.allStates(), quickActions.state, "sidebar");
        }
    }
}
