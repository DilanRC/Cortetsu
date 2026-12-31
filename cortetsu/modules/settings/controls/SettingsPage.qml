pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../theme"

// The one container every Settings page sits in: a single column, as in
// Windows 11 Settings, centred in the room the window leaves, so the space
// beside it is shared equally instead of piling up on one side.
Item {
    id: root

    // Handed over by Content to whatever page it loads.
    property var context: null
    property var controller: null

    // Dashboards and master-detail pages take the width that two columns
    // need, once there is room for them.
    property bool wide: false
    // Height of what the page pins over the top of the viewport.
    property real pinnedInset: 0
    readonly property real maxWidth: root.wide && root.width >= 1008 ? 1280 : 960
    readonly property real columnWidth: Math.min(width, maxWidth)
    readonly property real columnX: Math.round((width - columnWidth) / 2)
    default property alias content: column.data

    implicitHeight: column.implicitHeight

    ColumnLayout {
        id: column
        x: root.columnX
        width: root.columnWidth
        spacing: CortetsuDesign.spacingSpacious
    }
}
