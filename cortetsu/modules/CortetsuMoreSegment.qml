import QtQuick
import "../theme"
import "HubMetrics.js" as HubMetrics

// «Más»: the way to the parts of the Hub this screen has no room for
// (HubLayout.folded). It is there only while something is folded.
Item {
    id: root

    property bool engaged: false
    property bool vertical: false
    property bool compact: false
    property bool banded: false
    property string tooltipPlacement: "above"
    // Something behind it asks for attention.
    property bool attention: false
    // (key, modifiers) => bool: its open popout takes the keys typed here.
    property var keyHandler: null
    readonly property var metrics: HubMetrics.of(compact, CortetsuDesign.rowHeight)
    readonly property real centre: (vertical ? height : width) / 2

    readonly property Item buttonItem: button

    signal openRequested(real centerX, bool byKeyboard)
    signal hoverRequested(real centerX)
    signal hoverEnded()

    implicitWidth: metrics.island
    implicitHeight: metrics.island
    width: implicitWidth
    height: implicitHeight

    CortetsuIsland {}

    Item {
        id: keys
        Keys.onPressed: event => event.accepted = !!root.keyHandler?.(event.key, event.modifiers)
    }

    HubButton {
        id: button
        objectName: "hubMore"
        anchors.centerIn: parent
        buttonSize: root.metrics.statusButton
        iconSize: root.metrics.icon
        icon: "more_horiz"
        active: root.engaged
        indicator: root.attention
        tooltip: root.attention ? qsTr("Más, con algo que pide atención") : qsTr("Más")
        tooltipPlacement: root.tooltipPlacement
        Keys.forwardTo: [keys]
        onClicked: root.openRequested(root.centre, focusVisible)
        onHoveredChanged: hovered ? root.hoverRequested(root.centre) : root.hoverEnded()
    }
}
