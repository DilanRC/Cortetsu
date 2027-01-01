pragma Singleton

import QtQuick

// The translucent grounds on screen. A ground adds itself when it is built
// and its window (components/containers/GlassRegion.qml) asks the compositor
// to blur what is behind it, there and nowhere else.
QtObject {
    id: root

    property var grounds: []

    // How opaque a ground must stay for its secondary text to keep 4.5:1
    // and its accent and danger marks 3:1 over the worst thing that can be
    // behind it, black or white
    // (test-cortetsu-glass.py works it out for every theme). Dark grounds
    // carry 0.01 more for the wash of accent in a corner, which the real
    // pixels showed (test-surfaces-over-video-runtime.py).
    readonly property real floor: CortetsuDesign.lightGround ? 0.89 : 0.87
    // Without the blur a window's text could be read through that.
    readonly property real clearFloor: 0.94

    function add(ground: Item): void {
        if (!grounds.includes(ground))
            grounds = [...grounds, ground];
    }

    function remove(ground: Item): void {
        grounds = grounds.filter(other => other !== ground);
    }

    // What the eye gets: a parent that fades takes its children with it.
    function shown(ground: Item): bool {
        if (!ground?.visible)
            return false;
        let opacity = 1;
        for (let item = ground; item; item = item.parent)
            opacity *= item.opacity;
        // A blur is all or nothing: it comes in halfway through a fade.
        return opacity > 0.5;
    }
}
