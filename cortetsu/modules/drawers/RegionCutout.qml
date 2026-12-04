import QtQuick
import Quickshell

// A hole in the drawers' input mask where an open panel sits. It lives in
// its own file, not as an inline component of Regions.qml: after a few soft
// reloads Qt kept the inline type across engines and every cutout warned
// "Cannot find member data" (see docs/history/cortetsu-3.0/SESIONES_2026-12.md).
Region {
    // Panel aliases become null briefly while the drawer graph is being
    // constructed or torn down. An empty subtracting region is correct
    // during that interval and avoids invalid mask geometry.
    property Item panel: null
    // Where the panels' coordinate space starts inside the window.
    property real originX: 0
    property real originY: 0

    x: (panel?.x ?? 0) + originX
    y: (panel?.y ?? 0) + originY
    width: panel?.width ?? 0
    height: panel?.height ?? 0
    intersection: Intersection.Subtract
}
