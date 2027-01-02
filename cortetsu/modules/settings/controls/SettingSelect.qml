pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Material.js" as Material

// The one dropdown of Settings: the current choice and a chevron, and a list
// that opens over the page. Enter, Space or an arrow opens it, the arrows walk
// the list, Enter or Space takes the highlighted option and Escape leaves it
// as it was. The caller binds `current` to the real value, so a refused choice
// leaves the selection where it was.
Item {
    id: root

    // [{ value, label, icon?, name? }]: `name` becomes the option's objectName.
    property var options: []
    property var current
    property var pending
    property bool disabled: false
    property bool busy: false
    property string accessibleName: ""
    // The options exist as items only while the list is open: a page full of
    // dropdowns does not pay for lists nobody is looking at.
    property bool listing: false
    readonly property int currentIndex: root.options.findIndex(option => option.value === root.current)
    readonly property var shown: root.busy
        ? root.options.find(option => option.value === root.pending) ?? root.options[root.currentIndex]
        : root.options[root.currentIndex]
    readonly property string displayText: root.shown?.label ?? qsTr("Elegir")
    readonly property alias opened: popup.visible
    readonly property alias highlightedIndex: list.currentIndex
    signal chosen(var value)

    function open(): void {
        if (root.disabled || root.busy || root.options.length === 0)
            return;
        root.listing = true;
        // -1 when the real value is none of the options: nothing is
        // highlighted, so Enter closes the list instead of changing it.
        list.currentIndex = root.currentIndex;
        popup.open();
    }

    function close(): void {
        popup.close();
    }

    function pick(index: int): void {
        const option = root.options[index];
        popup.close();
        if (option && !root.disabled && !root.busy)
            root.chosen(option.value);
    }

    implicitWidth: Math.min(280, Math.max(128, row.implicitWidth + 24))
    implicitHeight: Math.max(34, CortetsuDesign.controlHeight)
    Layout.preferredWidth: implicitWidth
    Layout.minimumWidth: 96
    opacity: root.disabled ? 0.5 : 1
    activeFocusOnTab: !root.disabled || activeFocus

    Accessible.role: Accessible.ComboBox
    Accessible.name: root.accessibleName
    Accessible.description: root.displayText
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: root.open()

    Keys.onSpacePressed: root.open()
    Keys.onReturnPressed: root.open()
    Keys.onEnterPressed: root.open()
    Keys.onDownPressed: root.open()
    Keys.onUpPressed: root.open()

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: Material.cardRadius
        focused: root.activeFocus
        hovered: mouse.containsMouse && !root.disabled
        pressed: mouse.pressed
        baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.8)
        outlined: true
    }

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.rightMargin: CortetsuDesign.spacingCompact
        spacing: CortetsuDesign.spacingCompact

        CortetsuIcon {
            visible: root.busy || (root.shown?.icon ?? "").length > 0
            text: root.busy ? "progress_activity" : root.shown?.icon ?? ""
            iconSize: 16
            color: root.disabled ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
            Accessible.ignored: true
        }

        CortetsuText {
            objectName: "selectValue"
            Layout.fillWidth: true
            text: root.displayText
            textSize: CortetsuTypography.bodyPx
            elide: Text.ElideRight
            Accessible.ignored: true
        }

        CortetsuIcon {
            text: "expand_more"
            iconSize: 16
            color: root.disabled ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
            Accessible.ignored: true
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus();
            root.open();
        }
    }

    Popup {
        id: popup
        objectName: "selectPopup"
        x: root.width - width
        y: root.height + 4
        width: Math.max(root.width, Math.min(340, list.widest))
        height: Math.min(328, list.contentHeight + topPadding + bottomPadding)
        margins: CortetsuDesign.spacingCompact
        padding: CortetsuDesign.spacingUnit
        // Modal without a veil: a press outside only closes the list, and the
        // window's own Escape does not close Settings while it is open.
        modal: true
        dim: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: {
            root.listing = false;
            if (root.visible && !root.disabled)
                root.forceActiveFocus(Qt.TabFocusReason);
        }

        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: CortetsuDesign.motionFastMs }
        }

        background: Rectangle {
            // design-lint: allow token-literal-radius: the Fluent flyout radius
            radius: 8
            color: CortetsuDesign.colorSurfaceHigh
            border.width: 1
            border.color: CortetsuDesign.colorOutlineVariant
        }

        contentItem: ListView {
            id: list
            property real widest: 0
            clip: true
            focus: true
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            keyNavigationWraps: false
            // Matched by value: a new options array with the same choices
            // keeps every delegate.
            model: ScriptModel { values: root.listing ? root.options : []; objectProp: "value" }
            Keys.onReturnPressed: root.pick(currentIndex)
            Keys.onEnterPressed: root.pick(currentIndex)
            Keys.onSpacePressed: root.pick(currentIndex)
            Keys.onTabPressed: root.close()
            Keys.onBacktabPressed: root.close()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                    currentIndex = event.key === Qt.Key_Home ? 0 : count - 1;
                    event.accepted = true;
                }
            }

            delegate: Item {
                id: option

                required property var modelData
                required property int index
                readonly property bool selected: index === root.currentIndex
                readonly property bool highlighted: ListView.isCurrentItem

                objectName: modelData.name ?? `choice-${modelData.value}`
                width: ListView.view.width
                // Two lines for a long name: what tells one from another may be at its end.
                height: Math.max(36, optionLabel.implicitHeight + CortetsuDesign.spacingCompact * 2)
                Accessible.role: Accessible.ListItem
                Accessible.name: modelData.label
                Accessible.selected: selected
                Accessible.onPressAction: root.pick(index)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    // design-lint: allow token-literal-radius: an option inside the flyout, concentric with it
                    radius: 5
                    color: Qt.alpha(CortetsuDesign.colorOnSurface,
                        option.highlighted || pointer.containsMouse ? 0.09 : option.selected ? 0.05 : 0)
                    border.width: option.highlighted ? 2 : 0
                    border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.82)
                }

                Rectangle {
                    visible: option.selected
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    // design-lint: allow token-literal-radius: half the 3 px indicator
                    radius: 1.5
                    color: CortetsuDesign.colorIndicator
                }

                RowLayout {
                    id: line
                    anchors.fill: parent
                    anchors.leftMargin: CortetsuDesign.spacingComfortable
                    anchors.rightMargin: CortetsuDesign.spacingStandard
                    spacing: CortetsuDesign.spacingCompact

                    CortetsuIcon {
                        visible: (option.modelData.icon ?? "").length > 0
                        text: option.modelData.icon ?? ""
                        iconSize: 16
                        color: CortetsuDesign.colorOnSurfaceVariant
                        Accessible.ignored: true
                    }

                    CortetsuText {
                        id: optionLabel
                        objectName: "optionLabel"
                        Layout.fillWidth: true
                        text: option.modelData.label
                        textSize: CortetsuTypography.bodyPx
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        Accessible.ignored: true
                        onImplicitWidthChanged: list.widest = Math.max(list.widest, implicitWidth + 60)
                        Component.onCompleted: list.widest = Math.max(list.widest, implicitWidth + 60)
                    }
                }

                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pick(option.index)
                }
            }
        }
    }
}
