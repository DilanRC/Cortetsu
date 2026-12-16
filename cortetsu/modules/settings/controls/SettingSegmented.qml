pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Material.js" as Material

// Two or three short exclusive values as joined buttons, chosen in one press.
// One Tab stop: Left and Right take the neighbouring value. The caller binds
// `current` to the real value, so a refused choice leaves the mark in place.
FocusScope {
    id: root

    // [{ value, label, icon?, name? }]: `name` becomes the segment's objectName.
    property var options: []
    property var current
    property var pending
    property bool disabled: false
    property bool busy: false
    property string accessibleName: ""
    readonly property int currentIndex: root.options.findIndex(option => option.value === root.current)
    signal chosen(var value)

    function pick(index: int): void {
        const option = root.options[index];
        if (option && !root.disabled && !root.busy && option.value !== root.current)
            root.chosen(option.value);
    }

    implicitWidth: track.implicitWidth + 4
    implicitHeight: Math.max(34, CortetsuDesign.controlHeight)
    Layout.preferredWidth: implicitWidth
    opacity: root.disabled ? 0.5 : 1
    activeFocusOnTab: !root.disabled || activeFocus

    Accessible.role: Accessible.PageTabList
    Accessible.name: root.accessibleName
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus

    Keys.onLeftPressed: root.pick(Math.max(0, root.currentIndex - 1))
    Keys.onRightPressed: root.pick(Math.min(root.options.length - 1, root.currentIndex + 1))

    Rectangle {
        anchors.fill: parent
        radius: Material.cardRadius
        color: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.8)
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus ? Qt.alpha(CortetsuDesign.colorWashi, 0.82) : CortetsuDesign.colorOutlineVariant
    }

    Row {
        id: track
        x: 2
        y: 2
        height: root.height - 4

        Repeater {
            model: root.options

            delegate: Item {
                id: segment

                required property var modelData
                required property int index
                readonly property bool selected: index === root.currentIndex
                readonly property bool waiting: root.busy && modelData.value === root.pending

                objectName: modelData.name ?? `choice-${modelData.value}`
                height: track.height
                width: label.implicitWidth + 28
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.label
                Accessible.selected: selected
                Accessible.onPressAction: root.pick(index)

                Rectangle {
                    anchors.fill: parent
                    // design-lint: allow token-literal-radius: a segment inside the track, concentric with it
                    radius: Material.cardRadius - 2
                    color: segment.selected
                        ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.94)
                        : Qt.alpha(CortetsuDesign.colorOnSurface, pointer.containsMouse && !root.disabled ? 0.07 : 0)
                    border.width: segment.selected ? 1 : 0
                    border.color: Qt.alpha(CortetsuDesign.colorIndicator, 0.6)
                }

                CortetsuText {
                    id: label
                    anchors.centerIn: parent
                    text: segment.waiting ? qsTr("%1…").arg(segment.modelData.label) : segment.modelData.label
                    textSize: CortetsuTypography.bodySmallPx
                    font.weight: segment.selected ? Font.DemiBold : Font.Normal
                    color: segment.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
                    Accessible.ignored: true
                }

                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    enabled: !root.disabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.forceActiveFocus();
                        root.pick(segment.index);
                    }
                }
            }
        }
    }
}
