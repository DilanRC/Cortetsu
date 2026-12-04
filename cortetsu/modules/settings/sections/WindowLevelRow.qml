pragma ComponentBehavior: Bound

import QtQuick
import "../../../services"
import "../.."
import "../controls"
import "../../WindowStyle.js" as WindowStyle

// One numeric key of the Hyprland window look, with its limits from
// WindowStyle.js and the apply state of HyprWindowStyle.
SettingSliderRow {
    id: root

    required property string key
    property bool percent: false
    property bool plain: false
    readonly property var limits: WindowStyle.LIMITS[key]

    objectName: "window-" + key
    from: limits[0]
    to: limits[1]
    step: limits[2]
    value: WindowStyle.value(CortetsuConfig.windows, key)
    defaultValue: WindowStyle.DEFAULTS[key]
    defaultText: root.percent ? qsTr("%1 %").arg(Math.round(defaultValue * 100))
        : root.plain ? String(defaultValue) : qsTr("%1 px").arg(defaultValue)
    valueText: root.percent ? qsTr("%1 %").arg(Math.round(root.value * 100))
        : root.plain ? String(Math.round(root.value)) : qsTr("%1 px").arg(Math.round(root.value))
    status: HyprWindowStyle.state === "failed" ? "error" : ""
    statusText: HyprWindowStyle.state === "failed" ? qsTr("Hyprland no aplicó el cambio: %1").arg(HyprWindowStyle.error) : ""
    onMoved: next => CortetsuConfig.setWindowStyle(root.key, next)
}
