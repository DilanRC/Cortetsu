import QtQuick
import "../../components"
import "../../theme"
import ".."
import "FileChooserLogic.js" as Logic

// One entry of the file list. Focus stays on the list; the row only paints.
Item {
    id: root

    property string entryName
    property bool isDir: false
    property real size: -1
    property var modified: null
    // The keyboard cursor, and whether the entry is in the selection.
    property bool current: false
    property bool checked: false
    property bool listFocused: false
    property bool dimmed: false
    signal clicked(int modifiers)
    signal activated()

    readonly property string detail: {
        const parts = [];
        if (!root.isDir && root.size >= 0)
            parts.push(Logic.humanSize(root.size));
        const date = root.modified ? new Date(root.modified) : null;
        if (date && !isNaN(date.getTime())) {
            const old = Date.now() - date.getTime() > 300 * 86400000;
            parts.push(old ? CortetsuRegional.formatDate(date, "monthYear", false)
                : `${CortetsuRegional.formatDate(date, "weekdayDay", false)} · ${Qt.formatTime(date, CortetsuRegional.clockPattern)}`);
        }
        return parts.join(" · ");
    }

    implicitHeight: CortetsuDesign.rowHeight
    opacity: dimmed ? 0.5 : 1

    Accessible.role: Accessible.ListItem
    Accessible.name: root.entryName
    Accessible.description: `${root.isDir ? qsTr("Carpeta") : qsTr("Archivo")}. ${root.detail}`
    Accessible.selected: root.current
    Accessible.checkable: true
    Accessible.checked: root.checked

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusMedium
        active: root.current
        focused: root.current && root.listFocused
        baseColor: root.checked ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.62) : "transparent"
        activeColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.72)
        hoverColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.9)
        outlineColor: root.current && root.listFocused
            ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
            : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.14)
        outlined: root.current || root.checked
        hovered: mouse.containsMouse
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.rightMargin: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingStandard

        CortetsuIcon {
            anchors.verticalCenter: parent.verticalCenter
            text: root.checked ? "check_circle" : root.isDir ? "folder" : Logic.isImage(root.entryName) ? "image" : "draft"
            fill: root.checked ? 1 : 0
            iconSize: CortetsuDesign.iconMediumPx
            color: root.current ? CortetsuDesign.colorOnPrimaryContainer : root.isDir || root.checked ? CortetsuDesign.colorPrimary : CortetsuDesign.colorOnSurfaceVariant
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - parent.spacing * 2 - 28 - detail.implicitWidth)
            text: root.entryName
            textSize: CortetsuDesign.bodyPx
            color: root.current ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
            elide: Text.ElideMiddle
        }
        CortetsuText {
            id: detail
            anchors.verticalCenter: parent.verticalCenter
            text: root.detail
            textSize: CortetsuDesign.labelSmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            font.features: { "tnum": 1 }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: event => root.clicked(event.modifiers)
        onDoubleClicked: root.activated()
    }
}
