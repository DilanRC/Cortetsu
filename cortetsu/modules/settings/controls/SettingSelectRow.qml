pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

// A choice among named options, with its control on the right of the row. Two
// or three short options are joined buttons; four or more, long names and
// lists that change with the hardware (`presentation: "dropdown"`) are the
// dropdown. The caller binds `current` to the real value.
SettingRow {
    id: root

    property var options: []
    property var current
    property var pending
    // "auto" | "segmented" | "dropdown"
    property string presentation: "auto"
    readonly property bool segmented: root.presentation === "segmented"
        || (root.presentation === "auto" && root.options.length >= 2 && root.options.length <= 3
            && root.options.every(option => String(option.label).length <= 16))
    // For a row whose title only makes sense under its group's.
    property string accessibleName: root.title
    signal chosen(var value)

    // What an option means is part of choosing it: never cut.
    detailMaxLines: 100
    defaultText: (root.options.find(option => option.value === root.defaultValue)?.label) ?? ""
    resetCurrent: root.current
    onResetRequested: value => root.chosen(value)

    Loader {
        id: control
        Layout.preferredWidth: item ? (root.segmented ? item.implicitWidth : Math.min(item.implicitWidth, Math.max(128, root.width * 0.46))) : 0
        Layout.preferredHeight: item?.implicitHeight ?? 0
        sourceComponent: root.segmented ? segments : dropdown
    }

    Component {
        id: segments
        SettingSegmented {
            objectName: "select"
            options: root.options
            current: root.current
            pending: root.pending
            disabled: root.disabled
            busy: root.status === "busy"
            accessibleName: root.accessibleName
            onChosen: value => root.chosen(value)
        }
    }

    Component {
        id: dropdown
        SettingSelect {
            objectName: "select"
            options: root.options
            current: root.current
            pending: root.pending
            disabled: root.disabled
            busy: root.status === "busy"
            accessibleName: root.accessibleName
            onChosen: value => root.chosen(value)
        }
    }
}
