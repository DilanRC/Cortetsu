import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// One line of a list: what it is, what is known of it and what to do with it.
// The actions show for the row that has the pointer or the keyboard, and are in
// the reading order always.
Item {
    id: root

    property string icon: ""
    property color iconColor: CortetsuDesign.colorOnSurfaceVariant
    property string title: ""
    property string detail: ""
    property string meta: ""
    // State in words, with its icon: never colour alone.
    property string badge: ""
    property color badgeColor: CortetsuDesign.colorOnSurfaceVariant
    property bool selected: false
    property bool strike: false
    // Inside a delegate of its own, the list's mark comes from there.
    property bool current: ListView.isCurrentItem && (ListView.view?.activeFocus ?? false)
    // The actions are the point of the row: they do not wait for the pointer.
    property bool keepActions: false
    // The icon itself is a control (the circle of a task).
    property string iconAction: ""
    default property alias actions: actionRow.data
    signal clicked()
    signal iconClicked()

    readonly property bool hot: mouse.containsMouse || selected || actionRow.childFocus

    width: ListView.view ? ListView.view.width : implicitWidth
    implicitHeight: Math.max(CortetsuDesign.rowHeight, texts.implicitHeight + 18)

    Accessible.role: Accessible.ListItem
    Accessible.name: [root.title, root.badge, root.detail, root.meta].filter(text => text).join(", ")
    Accessible.selected: root.selected
    Accessible.onPressAction: root.clicked()

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusMedium
        active: root.selected
        focused: root.current || root.activeFocus
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        baseColor: "transparent"
        hoverColor: Qt.alpha(CortetsuDesign.colorOnSurface, 0.06)
        activeColor: CortetsuDesign.colorPrimaryContainer
        outlined: false
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Accessible.ignored: true
        onClicked: {
            if (root.ListView.view) {
                root.ListView.view.currentIndex = root.ListView.view.indexAt(root.x + 1, root.y + 1);
                root.ListView.view.forceActiveFocus();
            }
            root.clicked();
        }
    }
    CortetsuIcon {
        id: glyph
        visible: root.icon.length > 0
        x: CortetsuDesign.spacingStandard
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        iconSize: CortetsuTypography.iconSmallPx + 2
        color: root.iconColor
        MouseArea {
            anchors.fill: parent
            anchors.margins: -10
            enabled: root.iconAction.length > 0
            visible: enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.CheckBox
            Accessible.name: root.iconAction
            Accessible.onPressAction: root.iconClicked()
            onClicked: root.iconClicked()
        }
    }
    Column {
        id: texts
        anchors.left: glyph.visible ? glyph.right : parent.left
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.right: side.left
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        CortetsuText {
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
            color: root.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
            font.weight: root.selected ? Font.DemiBold : Font.Normal
            font.strikeout: root.strike
            elide: Text.ElideRight
        }
        CortetsuText {
            width: parent.width
            visible: text.length > 0
            text: root.detail
            textFormat: Text.PlainText
            textSize: CortetsuTypography.labelMediumPx
            color: root.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
            elide: Text.ElideRight
        }
    }
    Row {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.verticalCenter: parent.verticalCenter
        spacing: CortetsuDesign.spacingStandard
        CenterBadge {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.badge.length > 0
            text: root.badge
            tone: root.badgeColor
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: root.meta
            textSize: CortetsuTypography.labelMediumPx
            color: root.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
        }
        Row {
            id: actionRow
            property bool childFocus: children.some(child => child.activeFocus)
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit
            opacity: root.hot || root.current || root.keepActions ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }
        }
    }
}
