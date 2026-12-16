pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

// A choice among a few named options: the setting's card with the dropdown on
// its right. The caller binds `current` to the real value.
SettingRow {
    id: root

    property alias options: select.options
    property alias current: select.current
    property alias pending: select.pending
    signal chosen(var value)

    // What an option means is part of choosing it: never cut.
    detailMaxLines: 100
    defaultText: (root.options.find(option => option.value === root.defaultValue)?.label) ?? ""
    resetCurrent: root.current
    onResetRequested: value => root.chosen(value)

    SettingSelect {
        id: select
        objectName: "select"
        disabled: root.disabled
        busy: root.status === "busy"
        accessibleName: root.title
        Layout.maximumWidth: Math.max(128, root.width * 0.46)
        onChosen: value => root.chosen(value)
    }
}
