import QtQuick
import "../../../theme"

// Marks the setting a search result opened, then fades. `within` is the item
// whose coordinates the mark is placed in.
Rectangle {
    id: root

    required property Item within

    function show(item): void {
        const at = item.mapToItem(root.within, 0, 0);
        x = at.x - 4;
        y = at.y - 4;
        width = item.width + 8;
        height = item.height + 8;
        fadeOut.stop();
        opacity = 1;
        hold.restart();
    }

    visible: opacity > 0
    opacity: 0
    radius: CortetsuDesign.radiusMedium
    color: Qt.alpha(CortetsuDesign.colorPrimary, 0.12)
    border.width: 2
    border.color: CortetsuDesign.colorIndicator

    // How long the mark stays is reading time, not motion: it holds even
    // with reduced motion.
    Timer {
        id: hold
        interval: 1400
        onTriggered: fadeOut.restart()
    }

    NumberAnimation {
        id: fadeOut
        target: root
        property: "opacity"
        to: 0
        duration: CortetsuDesign.motionDeliberateMs
    }
}
