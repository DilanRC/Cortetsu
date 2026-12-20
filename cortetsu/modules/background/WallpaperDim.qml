import QtQuick
import "../../theme"

// The dim layer over the desktop wallpaper: black at `percent` % opacity.
// Background.qml loads it above 0 % and unloads it once the fade to 0 ends, so
// an undimmed desktop has no layer at all. It sits in the background window,
// below the desktop widgets and the lock, and it covers an Orbital renderer
// too (that one maps beneath this window). The change is a short fade, and
// none under reduced motion (motionStandardMs is 0 then).
Rectangle {
    id: root

    property int percent: 0
    // The length of the fade: the host passes the same value to its unload
    // timer, so the layer is never freed mid-fade. 0 (no fade) until given.
    property real fadeMs: 0
    // False for the first frame so a new layer fades in instead of appearing.
    property bool shown: false
    readonly property real target: Math.max(0, Math.min(80, percent)) / 100
    Component.onCompleted: shown = true

    // design-lint: allow color-untinted-neutral: dimming is toward black in every theme; a themed colour would tint the picture
    color: "black" // design-lint: allow token-literal-color: same reason, a literal on purpose
    opacity: shown ? target : 0
    // The layer takes no input: widgets and the desktop keep their events.
    enabled: false

    Behavior on opacity {
        NumberAnimation {
            duration: root.fadeMs
            easing.type: Easing.OutCubic
        }
    }
}
