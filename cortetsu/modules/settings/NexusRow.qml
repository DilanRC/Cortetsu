pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "Material.js" as Material

// One row of the sidebar, a category or (nested) one of its subpages: its icon and its full name. How the domain
// stands is not printed beside the name, where it would squeeze it; it is
// the row's tooltip and accessible description, and a vermillion dot marks
// a category that needs a look.
Item {
    id: root

    required property string icon
    required property string title
    property string value: ""
    property string alertText: ""
    property bool selected: false
    property bool collapsed: false
    // A subpage under its open category: indented and one step lower.
    property bool nested: false
    readonly property bool isNexusRow: true
    // A category with subpages to unfold shows a chevron. While they show,
    // the selection is drawn on the subpage (also the Tab stop) and the
    // category is only marked as the one that holds it; folded, it takes
    // the indicator back.
    property bool expandable: false
    property bool expanded: false
    readonly property bool marked: selected && !expanded
    readonly property bool holdsSelection: selected && expanded
    // The ring is for the keyboard. A click or opening Settings focuses the
    // row too, and the selection is already drawn.
    property bool quiet: false
    readonly property bool ringed: activeFocus && !quiet
    onActiveFocusChanged: if (!activeFocus) quiet = false
    readonly property bool alerting: alertText.length > 0
    signal activated()

    implicitHeight: nested ? Math.max(CortetsuDesign.controlHeight, label.implicitHeight + CortetsuDesign.spacingCompact) : CortetsuDesign.tabHeight
    // Only the open category is a Tab stop; the arrows reach the rest. A row
    // that holds the focus stays one until it lets go: Qt refuses to drop the
    // flag from the focused item, and would leave it set for good.
    activeFocusOnTab: marked || activeFocus

    Accessible.role: Accessible.PageTab
    Accessible.name: root.alerting ? qsTr("%1, requiere atención: %2").arg(root.title).arg(root.alertText) : root.title
    Accessible.description: root.value
    Accessible.selected: root.selected

    CortetsuSurface {
        anchors.fill: parent
        objectName: "selectionGround"
        radiusValue: CortetsuDesign.materialStyle === 2 ? CortetsuDesign.radiusSmall : Material.cardRadius
        active: root.marked
        focused: root.ringed
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        baseColor: root.holdsSelection ? Qt.alpha(CortetsuDesign.colorOnSurface, 0.035) : "transparent"
        hoverColor: Qt.alpha(CortetsuDesign.colorOnSurface, 0.07)
        activeColor: CortetsuDesign.colorPrimaryContainer
        outlineColor: Qt.alpha(CortetsuDesign.colorWashi, 0.82)
        outlined: false
    }

    // NavigationView's selection indicator: an accent bar on the left edge.
    Rectangle {
        objectName: "selectionIndicator"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        visible: root.marked
        width: 3
        height: 16
        radius: CortetsuDesign.materialStyle === 2 ? 0 : 1.5
        color: CortetsuDesign.colorIndicator
    }

    CortetsuIcon {
        id: glyph
        anchors.verticalCenter: parent.verticalCenter
        x: root.collapsed ? (root.width - width) / 2 : CortetsuDesign.spacingStandard + (root.nested ? CortetsuDesign.spacingComfortable : 2)
        text: root.icon
        fill: root.marked || root.selected ? 1 : 0
        iconSize: CortetsuTypography.iconSmallPx
        color: root.marked ? CortetsuDesign.colorOnPrimaryContainer
            : root.selected ? CortetsuDesign.colorIndicator : CortetsuDesign.colorOnSurfaceVariant
    }

    CortetsuIcon {
        id: chevron
        objectName: "chevron"
        visible: root.expandable && !root.collapsed
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: CortetsuDesign.spacingCompact
        text: "expand_more"
        iconSize: 16
        color: CortetsuDesign.colorOnSurfaceVariant
        rotation: root.expanded ? 180 : 0
        Accessible.ignored: true
        Behavior on rotation {
            NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
        }
    }

    CortetsuText {
        id: label
        objectName: "label"
        visible: !root.collapsed
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: glyph.right
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.right: alertDot.visible ? alertDot.left : chevron.visible ? chevron.left : parent.right
        anchors.rightMargin: CortetsuDesign.spacingCompact
        text: root.title
        textSize: root.nested ? CortetsuTypography.bodyPx : CortetsuTypography.bodyLargePx
        font.weight: root.selected ? Font.DemiBold : Font.Normal
        color: root.marked ? CortetsuDesign.colorOnPrimaryContainer
            : root.nested ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface
        elide: Text.ElideRight
        // A long subpage name takes a second line instead of being cut.
        wrapMode: root.nested ? Text.WordWrap : Text.NoWrap
        maximumLineCount: root.nested ? 2 : 1
    }

    Rectangle {
        id: alertDot
        objectName: "alertDot"
        visible: root.alerting
        width: 7
        height: 7
        radius: width / 2
        color: CortetsuDesign.colorVermillion
        anchors.verticalCenter: root.collapsed ? undefined : parent.verticalCenter
        anchors.right: chevron.visible ? chevron.left : parent.right
        anchors.rightMargin: root.collapsed ? 12 : chevron.visible ? CortetsuDesign.spacingUnit : CortetsuDesign.spacingStandard
        y: root.collapsed ? 8 : 0
    }

    CortetsuTooltip {
        target: root
        placement: "right"
        hovered: mouse.containsMouse
        // Keyboard focus only: a row focused on opening shows no tooltip.
        focused: root.ringed
        text: root.alerting ? `${root.title}: ${root.alertText}`
            : root.value.length > 0 ? `${root.title} · ${root.value}`
            : root.collapsed ? root.title : ""
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.quiet = true;
            root.forceActiveFocus();
            root.activated();
        }
    }

    Keys.onEnterPressed: root.activated()
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()
}
