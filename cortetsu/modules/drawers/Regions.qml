pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../bar" as Bar
import "HoverEdges.js" as HoverEdges
import ".."

Region {
    id: root

    required property Bar.BarWrapper bar
    required property Panels panels
    required property var win

    readonly property real borderThickness: CortetsuConfig.borderThickness
    readonly property real clampedThickness: CortetsuConfig.borderThickness

    x: bar.clampedWidth + win.dragMaskPadding
    y: HoverEdges.dragRegionInset(clampedThickness, win.dragMaskPadding)
    width: win.width - bar.clampedWidth - clampedThickness - win.dragMaskPadding * 2
    height: HoverEdges.dragRegionHeight(win.height, clampedThickness, win.dragMaskPadding)
    intersection: Intersection.Xor

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        panel: root.panels.dashboard
        y: 0
        height: (panel?.height ?? 0) * (1 - (root.panels.dashboard?.offsetScale ?? 1)) + root.borderThickness
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        panel: root.panels.launcher
        y: root.win.height - height - (panel?.dockOffset ?? 0)
        height: (panel?.height ?? 0) * (1 - (root.panels.launcher?.offsetScale ?? 1)) + root.borderThickness
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        id: sessionRegion
        panel: root.panels.sessionWrapper
        x: root.win.width - width
        width: (panel?.width ?? 0) * (1 - (root.panels.session?.offsetScale ?? 1)) + root.borderThickness + sidebarRegion.width
    }

    // Wherever the center opened (out of the Hub's system island), only
    // while it is shown.
    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        id: sidebarRegion
        panel: root.panels.sidebar
        width: (root.panels.sidebar?.offsetScale ?? 1) < 1 ? (panel?.width ?? 0) : 0
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        panel: root.panels.osdWrapper
        x: root.win.width - width
        width: root.panels.osd?.compactVisible ? 0
            : (panel?.width ?? 0) * (1 - (root.panels.osd?.offsetScale ?? 1)) + root.borderThickness + sessionRegion.width
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        // Follows the cards where they really sit: a top Hub pushes them
        // down, and a cutout fixed at y 0 left their action row (dismiss,
        // actions) outside the input mask, so clicks fell through.
        panel: root.panels.notifications
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        panel: root.panels.utilities
        height: (panel?.height ?? 0) * (1 - (root.panels.utilities?.offsetScale ?? 1)) + root.borderThickness
    }

    RegionCutout {
        originX: root.bar.implicitWidth
        originY: root.borderThickness
        panel: root.panels.popoutsWrapper
        width: (panel?.width ?? 0) * (1 - (root.panels.popoutsWrapper?.offsetScale ?? 1))
    }
}
