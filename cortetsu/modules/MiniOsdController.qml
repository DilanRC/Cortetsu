pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The mini OSD from outside: a preview of a reading on the focused screen
// (CortetsuShellState.previewMiniOsd). Its variant is chosen through the
// `variants` target (VariantsController.qml).
Scope {
    IpcHandler {
        target: "miniOsd"

        function preview(kind: string): string {
            return CortetsuShellState.previewMiniOsd(kind) ? "shown" : "not shown";
        }
        function isShown(): bool {
            return CortetsuShellState.miniOsdShown();
        }
    }
}
