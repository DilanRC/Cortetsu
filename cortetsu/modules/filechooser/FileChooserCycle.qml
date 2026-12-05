import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// A choice among a few labelled options, for the file filter and the portal's
// combo boxes. Left/Up and Right/Down, Space, Enter or a click step through
// them: filters rarely number more than a handful, so no popup is needed and
// the whole thing stays on the keyboard.
Item {
    id: root

    property var options: []
    property int currentIndex: 0
    property string caption: ""
    signal picked(int index)

    readonly property string currentLabel: options[currentIndex]?.label ?? ""

    activeFocusOnTab: false
    implicitWidth: Math.min(280, Math.max(140, row.implicitWidth + CortetsuDesign.spacingStandard * 2))
    implicitHeight: CortetsuDesign.controlHeight

    Accessible.role: Accessible.ComboBox
    Accessible.name: root.caption.length > 0 ? `${root.caption}: ${root.currentLabel}` : root.currentLabel
    Accessible.focusable: true
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: root.step(1)

    function step(delta: int): void {
        if (root.options.length < 2)
            return;
        root.picked((root.currentIndex + delta + root.options.length) % root.options.length);
    }

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusSmall
        baseColor: CortetsuDesign.colorSurfaceGlassStrong
        focused: root.activeFocus
        hovered: mouse.containsMouse
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingCompact

        CortetsuText {
            id: label
            width: parent.width - chevron.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentLabel
            textSize: CortetsuDesign.bodySmallPx
            color: CortetsuDesign.colorOnSurface
            elide: Text.ElideRight
        }
        CortetsuIcon {
            id: chevron
            anchors.verticalCenter: parent.verticalCenter
            visible: root.options.length > 1
            text: "unfold_more"
            iconSize: CortetsuDesign.iconSmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.step(1); }
    }

    Keys.onPressed: event => {
        const delta = event.key === Qt.Key_Left || event.key === Qt.Key_Up ? -1
            : [Qt.Key_Right, Qt.Key_Down, Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) ? 1 : 0;
        if (delta === 0)
            return;
        root.step(delta);
        event.accepted = true;
    }
}
