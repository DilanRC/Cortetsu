pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../calendar/CalendarModel.js" as Model
import "CalendarGrid.js" as Grid

// The month at a glance: a dot under the days with something. Arrows move the
// day; the sheet is one Tab stop.
Column {
    id: root
    property var day: new Date()
    property var today: new Date()
    property var events: []
    signal chosen(var date)

    spacing: CortetsuDesign.spacingCompact
    Item {
        width: parent.width
        height: 32
        CortetsuText { anchors.verticalCenter: parent.verticalCenter; text: CortetsuRegional.formatDate(root.day, "monthYear", true); font.weight: Font.DemiBold }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            CortetsuButton { compact: true; icon: "chevron_left"; tooltipText: qsTr("Mes anterior"); onClicked: root.chosen(Model.addMonths(root.day, -1)) }
            CortetsuButton { compact: true; icon: "chevron_right"; tooltipText: qsTr("Mes siguiente"); onClicked: root.chosen(Model.addMonths(root.day, 1)) }
        }
    }
    Grid {
        id: sheet
        readonly property real cell: Math.floor(root.width / 7)
        columns: 7
        activeFocusOnTab: true
        Accessible.role: Accessible.Table
        Accessible.name: qsTr("Mes, %1").arg(CortetsuRegional.formatDate(root.day, "longDay", false))
        Keys.onPressed: event => {
            const delta = ({ [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 })[event.key];
            if (delta) { root.chosen(Model.addDays(root.day, delta)); event.accepted = true; }
        }
        Repeater {
            model: 7
            CortetsuText {
                required property int index
                width: sheet.cell
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((index + 1) % 7, Locale.NarrowFormat).toUpperCase()
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }
        Repeater {
            model: 42
            Item {
                id: box
                required property int index
                readonly property var date: Model.addDays(Grid.sheetStart(root.day), index)
                readonly property bool chosenDay: Model.sameDay(date, root.day)
                readonly property bool current: Model.sameDay(date, root.today)
                width: sheet.cell
                height: 36
                Accessible.role: Accessible.Cell
                Accessible.name: CortetsuRegional.formatDate(date, "longDay", false)
                Accessible.selected: chosenDay
                Accessible.onPressAction: root.chosen(date)
                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: height / 2
                    color: box.chosenDay ? CortetsuDesign.colorPrimaryContainer : mouse.containsMouse ? Qt.alpha(CortetsuDesign.colorOnSurface, 0.06) : "transparent"
                    border.width: box.current || (box.chosenDay && sheet.activeFocus) ? 1 : 0
                    border.color: sheet.activeFocus && box.chosenDay ? CortetsuDesign.colorIndicator : CortetsuDesign.colorPrimary
                    CortetsuText {
                        anchors.centerIn: parent
                        text: box.date.getDate()
                        textSize: CortetsuTypography.labelMediumPx
                        font.weight: box.current ? Font.Bold : Font.Normal
                        color: box.chosenDay ? CortetsuDesign.colorOnPrimaryContainer : box.date.getMonth() === root.day.getMonth() ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                    }
                    Rectangle { anchors { bottom: parent.bottom; bottomMargin: 3; horizontalCenter: parent.horizontalCenter } width: 4; height: 4; radius: 2; visible: Model.eventsOn(root.events, box.date).length > 0; color: box.chosenDay ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorIndicator }
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: root.chosen(box.date) }
            }
        }
    }
}
