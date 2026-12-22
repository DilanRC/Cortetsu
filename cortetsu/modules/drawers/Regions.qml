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

    // Where the panels' coordinate space starts inside the window.
    readonly property real left: bar.implicitWidth
    readonly property real top: borderThickness
    property alias notificationsHole: notificationsRegion

    // One hole per open panel. They are plain Regions on purpose: Qt can drop
    // the storage of the properties a QML type declares while the object is
    // still alive ("Cannot find member data"), and a hole that lost its panel
    // leaves clicks falling through it. Without declared properties there is
    // nothing to drop.
    //
    // Panel aliases are null briefly while the drawers are built or torn down;
    // an empty hole is right then.
    Region {
        intersection: Intersection.Subtract
        x: (root.panels.dashboard?.x ?? 0) + root.left
        y: 0
        width: root.panels.dashboard?.width ?? 0
        height: (root.panels.dashboard?.height ?? 0) * (1 - (root.panels.dashboard?.offsetScale ?? 1)) + root.borderThickness
    }

    Region {
        intersection: Intersection.Subtract
        x: (root.panels.launcher?.x ?? 0) + root.left
        y: root.win.height - height - (root.panels.launcher?.dockOffset ?? 0)
        width: root.panels.launcher?.width ?? 0
        height: (root.panels.launcher?.height ?? 0) * (1 - (root.panels.launcher?.offsetScale ?? 1)) + root.borderThickness
    }

    Region {
        id: sessionRegion
        intersection: Intersection.Subtract
        x: root.win.width - width
        y: (root.panels.sessionWrapper?.y ?? 0) + root.top
        width: (root.panels.sessionWrapper?.width ?? 0) * (1 - (root.panels.session?.offsetScale ?? 1)) + root.borderThickness + sidebarRegion.width
        height: root.panels.sessionWrapper?.height ?? 0
    }

    // Wherever the center opened (out of the Hub's system island), only
    // while it is shown.
    Region {
        id: sidebarRegion
        intersection: Intersection.Subtract
        x: (root.panels.sidebar?.x ?? 0) + root.left
        y: (root.panels.sidebar?.y ?? 0) + root.top
        width: (root.panels.sidebar?.offsetScale ?? 1) < 1 ? (root.panels.sidebar?.width ?? 0) : 0
        height: root.panels.sidebar?.height ?? 0
    }

    Region {
        intersection: Intersection.Subtract
        x: root.win.width - width
        y: (root.panels.osdWrapper?.y ?? 0) + root.top
        width: root.panels.osd?.compactVisible ? 0
            : (root.panels.osdWrapper?.width ?? 0) * (1 - (root.panels.osd?.offsetScale ?? 1)) + root.borderThickness + sessionRegion.width
        height: root.panels.osdWrapper?.height ?? 0
    }

    // Follows the cards where they really sit: a top Hub pushes them down,
    // and a hole fixed at y 0 left their action row (dismiss, actions)
    // outside the input mask, so clicks fell through.
    Region {
        id: notificationsRegion
        intersection: Intersection.Subtract
        x: (root.panels.notifications?.x ?? 0) + root.left
        y: (root.panels.notifications?.y ?? 0) + root.top
        width: root.panels.notifications?.width ?? 0
        height: root.panels.notifications?.height ?? 0
    }

    Region {
        intersection: Intersection.Subtract
        x: (root.panels.popoutsWrapper?.x ?? 0) + root.left
        y: (root.panels.popoutsWrapper?.y ?? 0) + root.top
        width: (root.panels.popoutsWrapper?.width ?? 0) * (1 - (root.panels.popoutsWrapper?.offsetScale ?? 1))
        height: root.panels.popoutsWrapper?.height ?? 0
    }
}
