pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "SurfaceRegistry.js" as SurfaceRegistry

// The mini OSD from outside: which variant draws it (SurfaceRegistry.js,
// components) and a preview of a reading on the focused screen
// (CortetsuShellState.previewMiniOsd).
Scope {
    IpcHandler {
        target: "miniOsd"

        function variant(): string {
            return CortetsuConfig.variantFor("miniOsd");
        }
        function variants(): string {
            return JSON.stringify(SurfaceRegistry.variantsOf("miniOsd"));
        }
        // Chooses and saves the variant, as Settings does.
        function setVariant(variant: string): string {
            return CortetsuConfig.setVariant("miniOsd", variant) ? "ok" : "unknown variant";
        }
        function preview(kind: string): string {
            return CortetsuShellState.previewMiniOsd(kind) ? "shown" : "not shown";
        }
        function isShown(): bool {
            return CortetsuShellState.miniOsdShown();
        }
    }
}
