import QtQuick
import Quickshell
import "../services"
import "utilities/toasts" as Toasts

// The toasts of one monitor, stacked on its Hub's inner side at the screen's
// right (bottom right for a lateral Hub). They live in the Hub's window, which
// sizes itself with `room` and takes their rectangle into its input mask.
Toasts.Toasts {
    id: root

    required property string edge
    required property Item hubView
    required property real areaWidth
    required property real areaHeight
    required property ShellScreen output

    // A toast on this monitor asked for the keyboard: the Hub has to show.
    signal focusRequested()

    // What the window keeps for them on the Hub's inner side.
    readonly property real room: 6 + spacing + (visibleToasts.length === 0 ? 0
        : edge === "left" || edge === "right" ? implicitWidth : implicitHeight)

    x: edge === "left" ? hubView.width + spacing
        : edge === "right" ? hubView.x - width - spacing
        : areaWidth - width - spacing
    y: edge === "top" ? hubView.height + spacing
        : edge === "bottom" ? hubView.y - height - spacing
        : areaHeight - height - spacing
    z: 100

    Connections {
        target: CortetsuToaster

        function onFocusRequested(id: int): void {
            const screen = CortetsuShellState.forActive()?.modelData;
            if (!screen || screen !== root.output)
                return;
            root.focusRequested();
            Qt.callLater(() => root.focusToast(id));
        }
    }
}
