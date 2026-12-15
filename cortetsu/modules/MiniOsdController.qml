pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "ScreenPrefs.js" as ScreenPrefs

// The mini OSD from outside: a preview of a reading on the focused screen
// (CortetsuShellState.previewMiniOsd), where it sits there and what it keeps
// clear of (realm qa), and that screen's `osd.position`. Its variant is
// chosen through the `variants` target (VariantsController.qml).
Scope {
    IpcHandler {
        target: "miniOsd"

        function preview(kind: string): string {
            return CortetsuShellState.previewMiniOsd(kind) ? "shown" : "not shown";
        }
        function isShown(): bool {
            return CortetsuShellState.miniOsdShown();
        }
        // JSON: variant, position, edge, side, rect and area, and whether it
        // keeps clear of the Hub and the notification cards and off the top
        // centre; "null" with no focused screen.
        function placement(): string {
            return JSON.stringify(CortetsuShellState.componentsFor(CortetsuShellState.activeScreen())?.miniPlacement() ?? null);
        }
        // The focused screen's own osd.position (ScreenPrefs.OSD_POSITIONS),
        // or "" to follow the general value again.
        function setPosition(position: string): string {
            const screen = CortetsuShellState.activeScreen();
            if (!screen)
                return "no screen";
            if (position === "")
                CortetsuConfig.clearScreenOverride(ScreenPrefs.keyFor(screen), "osd.position");
            // setScreenOverride drops an unknown value silently; checking
            // first lets the caller hear "refused".
            else if (ScreenPrefs.OSD_POSITIONS.indexOf(position) >= 0)
                CortetsuConfig.setScreenOverride(screen, "osd.position", position);
            else
                return "refused";
            return "ok";
        }
    }
}
