pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../CortetsuTypography.js" as CortetsuTypography
import "PreferenceDefault.js" as PreferenceDefault

// "Back to default" for one setting. Shown only while the value differs from
// its default, so an untouched page carries no extra marks. The default
// comes from CortetsuConfig (captured before preferences.json is read) via
// `preference`, or from the caller via `defaultValue` for values that live
// elsewhere (theme tokens, window style).
CortetsuButton {
    id: root

    property string preference: ""
    property var defaultValue: preference.length > 0 ? CortetsuConfig.defaultOf(preference) : undefined
    property var currentValue
    // How the default reads to a person ("1,5 s", "Activado"), for the tooltip.
    property string defaultText: PreferenceDefault.describe(root.defaultValue)
    property string settingTitle: ""
    // A value that is "changed" by being present (a theme token override)
    // rather than by differing from a known default.
    property bool overridden: false
    readonly property bool modified: root.overridden || root.defaultValue !== undefined
        && !PreferenceDefault.same(root.currentValue, root.defaultValue)
    // Replaces "set the default" (dropping an override, inheriting).
    property var action: null
    // Tooltip when the button means something other than the default.
    property string hint: ""
    signal reset(var value)

    objectName: "resetToDefault"
    Layout.alignment: Qt.AlignVCenter
    visible: root.modified && root.enabled
    compact: true
    icon: "restart_alt"
    label: ""
    tooltipText: root.hint.length > 0 ? root.hint
        : root.defaultText.length > 0
        ? qsTr("Volver al valor predeterminado (%1)").arg(root.defaultText)
        : qsTr("Volver al valor predeterminado")
    Accessible.name: qsTr("Restablecer %1").arg(root.settingTitle)
    onClicked: root.action ? root.action() : root.reset(root.defaultValue)
}
