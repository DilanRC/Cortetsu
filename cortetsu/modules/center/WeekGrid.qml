pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../calendar/CalendarModel.js" as Model
import "CalendarGrid.js" as Grid

// One or seven days by hours. All-day events on top; the rest where they fall,
// side by side when they meet; a line at the hour it is.
FocusScope {
    id: root
    property var days: []
    property var today: new Date()
    property var events: []
    property string selectedId: ""
    property real wantedY: -1
    property alias contentY: hours.contentY
    signal opened(var event)

    readonly property real gutter: 52
    readonly property real hour: 46
    readonly property real column: (width - gutter - 8) / Math.max(1, days.length)
    readonly property int bands: Math.min(3, Math.max(0, ...days.map(day => Grid.allDay(events, day).length)))

    // At eight, or at the first thing of these days if it is earlier.
    function settle(): void {
        const first = Math.min(480, ...root.days.map(day => Grid.timed(root.events, day)[0]?.from ?? 480));
        hours.contentY = root.wantedY >= 0 ? root.wantedY : Math.max(0, first / 60 * root.hour - 12);
        root.wantedY = -1;
    }
    onVisibleChanged: if (visible) Qt.callLater(settle)
    Component.onCompleted: Qt.callLater(settle)
    readonly property CenterEntry entry: CenterEntry { scope: root }
    activeFocusOnTab: true
    Keys.onUpPressed: hours.contentY = Math.max(0, hours.contentY - root.hour)
    Keys.onDownPressed: hours.contentY = Math.min(hours.contentHeight - hours.height, hours.contentY + root.hour)

    component Block: Rectangle {
        id: block
        required property var event
        property string hourText: ""
        readonly property color own: event.color || CortetsuDesign.colorPrimary
        radius: CortetsuDesign.radiusSmall
        // The calendar's colour is a bar and a tint: the text keeps the theme's.
        color: Qt.tint(CortetsuDesign.colorSurfaceHigh, Qt.alpha(own, press.containsMouse ? 0.3 : 0.2))
        border.width: activeFocus ? 2 : root.selectedId === event.id ? 2 : 0
        border.color: activeFocus ? CortetsuDesign.colorIndicator : CortetsuDesign.colorPrimary
        clip: true
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: `${event.title || qsTr("(Sin título)")}, ${hourText || qsTr("todo el día")}, ${event.calendarName}`
        Accessible.onPressAction: root.opened(event)
        Keys.onReturnPressed: root.opened(event)
        Keys.onSpacePressed: root.opened(event)
        Rectangle { width: 3; height: parent.height; color: block.own }
        Column {
            x: 8
            y: 3
            width: parent.width - 12
            CortetsuText { width: parent.width; text: block.event.title || qsTr("(Sin título)"); textFormat: Text.PlainText; textSize: CortetsuTypography.labelMediumPx; font.weight: Font.DemiBold; elide: Text.ElideRight; wrapMode: block.height > 60 ? Text.Wrap : Text.NoWrap; maximumLineCount: 2 }
            CortetsuText { width: parent.width; visible: block.height > 34 && text.length > 0 && implicitWidth <= width; text: block.hourText; textSize: CortetsuTypography.labelSmallPx; elide: Text.ElideRight }
        }
        MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: root.opened(block.event) }
    }

    Row {
        id: heads
        x: root.gutter
        height: 44
        Repeater {
            model: root.days
            Column {
                id: head
                required property var modelData
                readonly property bool current: Model.sameDay(modelData, root.today)
                width: root.column
                CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Qt.locale().dayName(head.modelData.getDay(), Locale.ShortFormat); textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: number.implicitWidth + 20
                    height: number.implicitHeight + 4
                    radius: height / 2
                    color: head.current ? CortetsuDesign.colorPrimaryContainer : "transparent"
                    CortetsuText { id: number; anchors.centerIn: parent; text: head.current ? qsTr("%1 · hoy").arg(head.modelData.getDate()) : head.modelData.getDate(); textSize: CortetsuTypography.titleSmallPx; font.weight: head.current ? Font.Bold : Font.Normal; color: head.current ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface }
                }
            }
        }
    }
    Item {
        id: allDay
        anchors { top: heads.bottom; left: parent.left; right: parent.right }
        height: root.bands * 26
        Repeater {
            model: root.days
            Item {
                id: slot
                required property var modelData
                required property int index
                readonly property var found: Grid.allDay(root.events, modelData)
                x: root.gutter + index * root.column
                width: root.column
                Repeater {
                    model: slot.found.slice(0, slot.found.length > 3 ? 2 : 3)
                    Block { required property var modelData; required property int index; event: modelData; x: 2; y: index * 26; width: slot.width - 4; height: 24 }
                }
                CortetsuText { visible: slot.found.length > 3; x: 8; y: 54; text: qsTr("y %1 más").arg(slot.found.length - 2); textSize: CortetsuTypography.labelSmallPx; color: CortetsuDesign.colorOnSurfaceVariant }
            }
        }
    }
    CortetsuDivider { id: line; anchors { top: allDay.bottom; topMargin: 4 } width: parent.width }
    Flickable {
        id: hours
        anchors { top: line.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        contentHeight: 24 * root.hour
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        Repeater {
            model: 24
            Item {
                id: mark
                required property int index
                y: index * root.hour
                width: hours.width
                height: root.hour
                CortetsuText { y: -height / 2; width: root.gutter - 10; visible: mark.index > 0; horizontalAlignment: Text.AlignRight; text: Qt.formatTime(new Date(2026, 0, 1, mark.index), CortetsuRegional.clockPattern); textSize: CortetsuTypography.labelSmallPx; color: CortetsuDesign.colorOnSurfaceVariant }
                Rectangle { x: root.gutter; width: parent.width - x; height: 1; color: Qt.alpha(CortetsuDesign.colorOutline, 0.22) }
            }
        }
        Repeater {
            model: root.days
            Item {
                id: lane
                required property var modelData
                required property int index
                x: root.gutter + index * root.column
                width: root.column
                height: 24 * root.hour
                Rectangle { width: 1; height: parent.height; color: Qt.alpha(CortetsuDesign.colorOutline, 0.22) }
                Repeater {
                    model: Grid.timed(root.events, lane.modelData)
                    Block {
                        required property var modelData
                        event: modelData.event
                        hourText: `${Qt.formatTime(new Date(event.start), CortetsuRegional.clockPattern)} – ${Qt.formatTime(new Date(event.end), CortetsuRegional.clockPattern)}`
                        x: 3 + modelData.column * (lane.width - 6) / modelData.columns
                        y: modelData.from / 60 * root.hour + 1
                        width: (lane.width - 6) / modelData.columns - 2
                        height: (modelData.to - modelData.from) / 60 * root.hour - 2
                    }
                }
                Rectangle {
                    visible: Model.sameDay(lane.modelData, root.today)
                    y: (root.today.getHours() + root.today.getMinutes() / 60) * root.hour
                    width: parent.width
                    height: 2
                    color: CortetsuDesign.colorVermillion
                    Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: parent.color }
                }
            }
        }
    }
}
