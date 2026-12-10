pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// A choice among a few named options, laid out as pills that wrap to the
// width they have. Arrows move between options; the caller binds `current`
// to the real value, so a refused choice leaves the selection where it was.
ColumnLayout {
    id: root

    property string title: ""
    property string detail: ""
    // [{ value, label, icon?, name? }]: `name` becomes the chip's objectName.
    property var options: []
    property var current
    property var pending
    property bool disabled: false
    property string status: ""
    property string statusText: ""
    // Back to default, as in SettingRow.
    property string preference: ""
    property var defaultValue: preference.length > 0 ? CortetsuConfig.defaultOf(preference) : undefined
    property string defaultText: (root.options.find(o => o.value === root.defaultValue)?.label) ?? ""
    readonly property alias modified: resetButton.modified
    property alias overridden: resetButton.overridden
    property alias resetAction: resetButton.action
    property alias resetHint: resetButton.hint
    signal chosen(var value)

    Layout.fillWidth: true
    Layout.margins: CortetsuDesign.spacingStandard
    spacing: CortetsuDesign.spacingCompact

    function move(from: int, delta: int): void {
        const next = chips.itemAt(Math.max(0, Math.min(chips.count - 1, from + delta)));
        if (next)
            next.forceActiveFocus(Qt.TabFocusReason);
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.title.length > 0 || resetButton.visible
        // Room for the reset mark from the start: the row does not grow
        // (and move the controls under the pointer) when a value changes.
        Layout.minimumHeight: resetButton.implicitHeight
        spacing: CortetsuDesign.spacingStandard

        CortetsuText {
            Layout.fillWidth: true
            text: root.title
            textSize: CortetsuTypography.bodyLargePx
            elide: Text.ElideRight
        }

        ResetButton {
            id: resetButton
            defaultValue: root.defaultValue
            currentValue: root.current
            settingTitle: root.title
            defaultText: root.defaultText
            enabled: !root.disabled
            onReset: value => root.chosen(value)
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingCompact

        Repeater {
            id: chips
            // Matched by value: a new options array with the same choices
            // keeps every chip instead of rebuilding them.
            model: ScriptModel { values: root.options; objectProp: "value" }

            ChoiceChip {
                required property var modelData
                required property int index
                objectName: modelData.name ?? `choice-${modelData.value}`
                label: modelData.label
                icon: modelData.icon ?? ""
                selected: root.current === modelData.value
                busy: root.pending === modelData.value && root.status === "busy"
                disabled: root.disabled
                Keys.onLeftPressed: root.move(index, -1)
                Keys.onRightPressed: root.move(index, 1)
                onClicked: root.chosen(modelData.value)
            }
        }
    }

    CortetsuText {
        objectName: "rowDetail"
        Layout.fillWidth: true
        visible: text.length > 0
        text: root.status === "error" || root.status === "busy" ? root.statusText || root.detail : root.detail
        textSize: CortetsuTypography.bodySmallPx
        color: root.status === "error" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
    }
}
