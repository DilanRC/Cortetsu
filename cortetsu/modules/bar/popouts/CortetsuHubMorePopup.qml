pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../theme"
import "../.."

// What the Hub of this monitor has no room for (HubLayout.folded), as a list:
// each row does what its control in the Hub would do.
CortetsuPopupSurface {
    id: root
    required property var popouts

    readonly property var hub: CortetsuShellState.forScreen(popouts.screen)?.cortetsuState?.bottomHub ?? null
    readonly property var rows: hub?.foldedRows ?? []
    // The row the keyboard is on; -1 until a key is typed.
    property int selected: -1
    // The list can outlive its closing: it opens again with nothing chosen.
    readonly property bool shown: popouts.hasCurrent && popouts.currentName === "hubmore"
    onShownChanged: if (!shown) selected = -1

    implicitWidth: 300
    implicitHeight: body.implicitHeight + CortetsuDesign.spacingComfortable * 2

    // Everything fits again, or the last of it was closed.
    onRowsChanged: {
        if (rows.length === 0 && popouts.currentName === "hubmore")
            popouts.close();
        else if (selected >= rows.length)
            selected = rows.length - 1;
    }

    function selectInitial(): void { selected = rows.length > 0 ? 0 : -1; }

    function handleKey(key: int, modifiers: int): bool {
        const back = key === Qt.Key_Up || key === Qt.Key_Backtab || (key === Qt.Key_Tab && (modifiers & Qt.ShiftModifier));
        if (rows.length > 0 && (back || key === Qt.Key_Down || key === Qt.Key_Tab)) {
            selected = selected < 0 ? (back ? rows.length - 1 : 0) : (selected + (back ? rows.length - 1 : 1)) % rows.length;
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
            if (selected < 0)
                selectInitial();
            else
                hub?.activateFolded(rows[selected].id);
        } else if (key === Qt.Key_Escape) {
            popouts.close();
        } else {
            return false;
        }
        return true;
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingUnit

        CortetsuPopoutHeader {
            icon: "more_horiz"
            title: qsTr("Más")
            detail: qsTr("Lo que no cabe")
            settingsPage: "screens"
            popouts: root.popouts
        }

        ListView {
            objectName: "hubMoreList"
            Layout.fillWidth: true
            // As long as its rows, and never taller than the screen lets it be.
            implicitHeight: Math.min(contentHeight, (root.popouts.screen?.height ?? 720) * 0.6)
            clip: true
            interactive: contentHeight > height
            spacing: CortetsuDesign.spacingUnit
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.selected
            model: ScriptModel {
                values: root.rows
                objectProp: "id"
            }
            delegate: CortetsuListRow {
                required property var modelData
                required property int index
                objectName: `hubMore-${modelData.id}`
                width: ListView.view.width
                icon: modelData.icon
                iconSource: modelData.iconSource
                title: modelData.title
                subtitle: modelData.detail
                selected: index === root.selected
                onClicked: root.hub?.activateFolded(modelData.id)
            }
        }
    }
}
