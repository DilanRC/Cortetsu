import QtQuick
import "../../theme"

// Hosts the dim layer of one output. At 0 % it holds no WallpaperDim at all
// (an inactive Loader: no scene node, no texture). The layer is loaded on the
// first value above 0 and unloaded when the fade to 0 has ended, which is
// decided here by a timer and not by reading the layer's own opacity (that
// makes the Loader's `active` depend on its `item`: a binding loop).
Item {
    id: root

    property int percent: 0
    // False while there is no wallpaper of Cortetsu to dim.
    property bool available: true
    // One constant for the fade and for the timer that frees the layer.
    readonly property real fadeMs: CortetsuDesign.motionStandardMs
    readonly property Item dimItem: loader.item
    // From the first value above 0 until the fade to 0 is over.
    property bool held: false

    function sync(): void {
        if (percent > 0) {
            unload.stop();
            held = true;
        } else if (held) {
            unload.restart();
        }
    }

    onPercentChanged: sync()
    Component.onCompleted: sync()

    Timer {
        id: unload
        // The length of the fade (0 under reduced motion) plus a margin; this
        // only decides when to free the layer, never when a result is due.
        interval: root.fadeMs + 50
        onTriggered: root.held = false
    }

    Loader {
        id: loader
        anchors.fill: parent
        active: root.held && root.available
        sourceComponent: WallpaperDim { percent: root.percent; fadeMs: root.fadeMs }
    }
}
