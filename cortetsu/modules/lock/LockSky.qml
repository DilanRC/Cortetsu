import QtQuick
import "../../components"
import "../../theme"

// The sky in front of the blurred wallpaper (Nebula's LockStars and
// NebulaClouds, redrawn): a fixed star field, a few twinkling stars and
// clouds of the scheme's colours drifting slowly around the centre. Washes
// go through CortetsuInkPanel, the one painter of washes.
//
// The clock is the lock's (`LockClock`): an animation per cloud and per star
// repainted at the panel's refresh rate (144 Hz) for motion that crosses a
// pixel in a second. The same lesson as the Hub visualiser: slow motion comes
// from one slow clock, which stops with the outputs off.
Item {
    id: root

    property real centerY: height * 0.4
    // The lock's slow clock in ms; the sky is still while it is.
    property real clockMs: 0
    readonly property real drift: (clockMs % orbitPeriodMs) / orbitPeriodMs * Math.PI * 2
    readonly property var palette: [CortetsuDesign.colorPrimary, CortetsuDesign.colorIndicator,
        CortetsuDesign.colorSecondary, CortetsuDesign.colorPrimaryContainer, CortetsuDesign.colorVermillion]
    readonly property real unit: Math.max(0.7, height / 1080)
    readonly property int orbitPeriodMs: 120000
    readonly property color starlight: CortetsuDesign.readable(CortetsuDesign.colorWashi, [CortetsuDesign.colorScrim], 7)
    onStarlightChanged: staticStars?.requestPaint()

    function rand(seed: real): real {
        const x = Math.sin(seed * 12.9898 + 78.233) * 43758.5453;
        return x - Math.floor(x);
    }

    // InOutSine ramp over u = 0..1, the easing of the animations it replaces.
    function ease(u: real): real {
        return (1 - Math.cos(Math.PI * Math.max(0, Math.min(1, u)))) / 2;
    }

    // A star's opacity at the sky's clock: dark for `delay`, then a rise and a fall.
    function twinkle(delay: real, rise: real, fall: real): real {
        const t = clockMs % (delay + rise + fall);
        if (t < delay)
            return 0;
        return 0.9 * (t < delay + rise ? ease((t - delay) / rise) : 1 - ease((t - delay - rise) / fall));
    }

    Repeater {
        model: 14
        delegate: CortetsuInkPanel {
            required property int index
            readonly property real r: (90 + root.rand(index + 1) * 120) * root.unit
            readonly property real angle: root.rand(index + 40) * Math.PI * 2 + root.drift
            readonly property real dist: (40 + root.rand(index + 80) * 340) * root.unit
            width: r * 2
            height: r * 2
            radius: r
            x: root.width / 2 + Math.cos(angle) * dist - r
            y: root.centerY + Math.sin(angle) * dist * 0.7 - r
            groundAlpha: 0
            grain: 0
            hairline: false
            marks: false
            wash: root.palette[index % 5]
            washAlpha: 0.22
            washX: 0.5
            washY: 0.5
            washReach: 0.5
        }
    }

    Canvas {
        id: staticStars
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.fillStyle = root.starlight;
            for (let i = 0; i < 260; ++i) {
                const big = root.rand(i + 1) > 0.9;
                ctx.globalAlpha = big ? 0.9 : 0.45;
                ctx.beginPath();
                ctx.arc(root.rand(i + 2) * width, root.rand(i + 3) * height, big ? 1.4 : 0.8, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }

    Repeater {
        model: 18
        delegate: Rectangle {
            id: star
            required property int index
            x: root.rand(index * 7 + 101) * root.width
            y: root.rand(index * 7 + 102) * root.height
            width: CortetsuDesign.spacingUnit / 2
            height: width
            radius: height / 2
            color: root.starlight
            readonly property real twinkleDelay: 400 + root.rand(index + 300) * 3200
            readonly property int brightenMs: 900
            readonly property int dimMs: 1300
            opacity: root.twinkle(twinkleDelay, brightenMs, dimMs)
        }
    }
}
