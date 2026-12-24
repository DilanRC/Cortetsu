pragma ComponentBehavior: Bound

import Quickshell.Io

// Integrations Center: shortcut "center" (SUPER+O) and IPC target "center".
RetainedSurfaceController {
    id: root

    surfaceKey: "center"
    ipcTarget: "center"
    shortcutName: "center"
    shortcutDescription: "Toggle the Integrations Center"

    IpcHandler {
        target: "centerPage"
        // A section by its id (github, calendar…), or a place as JSON.
        function show(place: string): void {
            let ref = place;
            if (place.startsWith("{"))
                try { ref = JSON.parse(place); } catch (_) {}
            CortetsuShellState.openCenter(ref);
        }
        function current(): string { return CortetsuShellState.centerPlace; }
    }
}
