import QtQuick
import Quickshell
import "../../theme"
import "../../services"
import ".."

Item {
    id: root

    required property ShellScreen screen
    required property Item wallpaper

    readonly property bool hasFloatingWorkspace: {
        const monitor = CortetsuHypr.monitorFor(root.screen);
        return monitor?.activeWorkspace?.toplevels?.values?.every(t => t.lastIpcObject?.floating) ?? true;
    }
    readonly property bool shouldBeActive:
        CortetsuConfig.visualiserEnabled
        && (!CortetsuConfig.visualiserAutoHide || root.hasFloatingWorkspace)
    property real offset: root.shouldBeActive ? 0 : (root.screen?.height ?? 0) * 0.2
    readonly property string form: CortetsuConfig.visualiserForm
    // The ring and the mirror hang in the middle; the rest stand on the edge.
    readonly property bool centred: form === "ring" || form === "mirror"

    opacity: root.shouldBeActive ? 1 : 0
    // Faded out (auto-hide on a tiled workspace) it is not painted at all,
    // and it lets go of the analyser.
    visible: opacity > 0
    anchors.fill: parent

    CortetsuSpectrumView {
        objectName: "visualiserSpectrum"
        x: (parent.width - width) / 2
        y: (root.centred ? (parent.height - height) / 2 : parent.height - height - CortetsuConfig.borderThickness) + root.offset
        width: root.form === "ring" ? height
            : parent.width - 2 * CortetsuConfig.borderThickness - 8 * CortetsuConfig.visualiserSpacing
        height: Math.round(parent.height * (root.form === "ring" ? 0.62 : root.form === "mirror" ? 0.4 : 0.45))
        active: root.visible
        form: root.form
        count: CortetsuSpectrum.barCount
        gap: Math.max(1, 2 * CortetsuConfig.visualiserSpacing)
        rounding: CortetsuConfig.visualiserRounding
        opacity: 0.7
    }

    Behavior on opacity { NumberAnimation { duration: CortetsuDesign.motionStandardMs } }
    Behavior on offset { NumberAnimation { duration: CortetsuDesign.motionStandardMs } }
}
