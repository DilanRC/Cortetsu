import QtQuick

// The wheel moves the selection a window per notch; a touchpad's small
// deltas add up to one. Placed above the cards with no buttons of its own,
// so it sees the wheel and leaves clicks to the cards.
MouseArea {
    id: root

    required property var controller
    property real carried: 0

    acceptedButtons: Qt.NoButton
    onWheel: event => {
        root.carried += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
        while (Math.abs(root.carried) >= 120) {
            root.controller.advance(root.carried > 0 ? -1 : 1);
            root.carried -= root.carried > 0 ? 120 : -120;
        }
        event.accepted = true;
    }
}
