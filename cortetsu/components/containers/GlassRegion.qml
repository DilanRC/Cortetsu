pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../theme"

// The part of a window the compositor blurs behind: its translucent grounds,
// wherever they have moved to.
Region {
    id: root

    required property Item content

    readonly property Variants tracked: Variants {
        model: CortetsuGlass.grounds.filter(ground => ground.glass && ground.Window.window === root.content.Window.window)

        Region {
            id: area
            required property Item modelData
            readonly property TransformWatcher watcher: TransformWatcher {
                a: root.content
                b: area.modelData
            }
            readonly property rect box: {
                area.watcher.transform;
                return CortetsuGlass.shown(area.modelData)
                    ? area.modelData.mapToItem(null, 0, 0, area.modelData.width, area.modelData.height)
                    : Qt.rect(0, 0, 0, 0);
            }
            // Inwards, so no blurred line shows outside a ground's edge.
            x: Math.ceil(box.x)
            y: Math.ceil(box.y)
            width: Math.max(0, Math.floor(box.x + box.width) - x)
            height: Math.max(0, Math.floor(box.y + box.height) - y)
            // Null for a moment when its ground is destroyed, before this goes too.
            radius: Math.round(area.modelData?.radius ?? 0)
        }
    }

    regions: tracked.instances
}
