import QtQuick
import QtQuick.Controls
import "WeTheme.js" as We

// Thin accent bar at the right edge of a list, as in the original.
ScrollBar {
    id: root
    policy: ScrollBar.AsNeeded
    minimumSize: 0.06
    implicitWidth: 6
    background: null
    contentItem: Rectangle {
        implicitWidth: 4
        color: We.scrollbar
        opacity: root.size < 1 ? 1 : 0
    }
}
