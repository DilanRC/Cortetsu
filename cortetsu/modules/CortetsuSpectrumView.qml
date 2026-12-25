pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../services"
import "../services/SpectrumForms.js" as Forms
import "../theme"
import "desktop"

// The sound playing, drawn. It holds the analyser only while `active`, so a
// spectrum nobody sees costs nothing (cava stops with its last viewer).
//
// Heights are not animated: cava already smooths its 30 Hz frames, and
// animating the bars repainted at the panel's 144 Hz (16 s of CPU a minute
// against 6 without, measured 2026-12-16).
Item {
    id: root

    property bool active: true
    // SpectrumForms.js: bars, mirror, dots, wave, ring, horizon.
    property string form: "bars"
    property int count: 24
    property real gap: 3
    property real rounding: 1
    property color from: CortetsuDesign.colorPrimary
    property color to: CortetsuDesign.colorSecondary
    // The hole of the ring, as a fraction of its radius: a cover goes in it.
    property real hole: 0.62
    // What a silent bar keeps, in pixels.
    property real rest: 2

    // Read by nobody while hidden, so the 30 Hz feed evaluates nothing.
    readonly property var levels: root.active ? Forms.resample(CortetsuSpectrum.values, root.count) : root.silence
    readonly property var silence: Array(root.count).fill(0)

    readonly property bool wave: root.form === "wave"
    readonly property bool ring: root.form === "ring"
    readonly property real side: Math.min(width, height)
    readonly property real inner: side / 2 * hole
    readonly property real pitch: ring ? 2 * Math.PI * inner / count : (width + gap) / count
    readonly property real bar: Math.max(1, pitch - gap)
    // Where the bars stand: "horizon" keeps the lower part for the reflection.
    readonly property real ground: form === "horizon" ? height * 0.68 : height

    ServiceUse {
        target: CortetsuSpectrum
        active: root.active
    }

    Repeater {
        model: root.wave ? 0 : root.count

        Rectangle {
            id: mark
            required property int index
            readonly property int sample: Forms.sampleFor(root.form, index, root.count)
            readonly property real level: root.levels[sample] ?? 0
            readonly property real reach: root.ring ? root.side / 2 - root.inner : root.ground

            width: root.bar
            height: root.form === "dots" ? Math.min(root.bar, reach) : Math.max(root.rest, reach * level)
            x: root.ring ? (root.width - width) / 2 : index * root.pitch
            y: root.ring ? root.height / 2 - root.inner - height
                : root.form === "mirror" ? (reach - height) / 2
                : root.form === "dots" ? (reach - height) * (1 - level)
                : reach - height
            radius: Math.min(width, height) / 2 * Math.min(1, root.rounding)
            color: Qt.tint(root.from, Qt.alpha(root.to, sample / Math.max(1, root.count - 1)))
            transform: Rotation {
                angle: root.ring ? 180 + mark.index * 360 / root.count : 0
                origin.x: mark.width / 2
                origin.y: mark.height + root.inner
            }
        }
    }

    Repeater {
        model: root.form === "horizon" ? root.count : 0

        Rectangle {
            required property int index
            x: index * root.pitch
            y: root.ground + root.gap
            width: root.bar
            height: Math.max(0, (root.height - y) * (root.levels[index] ?? 0))
            radius: Math.min(width, height) / 2 * Math.min(1, root.rounding)
            color: Qt.tint(root.from, Qt.alpha(root.to, index / Math.max(1, root.count - 1)))
            opacity: 0.28
        }
    }

    Loader {
        anchors.fill: parent
        active: root.wave
        sourceComponent: Shape {
            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    x1: 0; y1: 0
                    x2: 0; y2: root.height
                    GradientStop { position: 0; color: root.from }
                    GradientStop { position: 1; color: Qt.alpha(root.to, 0.15) }
                }
                PathPolyline {
                    path: Forms.wave(root.levels, root.width, root.height).map(point => Qt.point(point[0], point[1]))
                }
            }
        }
    }
}
