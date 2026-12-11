pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../components"
import "../../theme"
import "../../utils"
import "../CortetsuTypography.js" as CortetsuTypography
import "SwitcherLogic.js" as Logic

// The classic variant of the switcher: one panel with the app icon of each
// window in rows, and the title of the selected one underneath. No window is
// captured, so it opens without a screen copy and shows nothing of what the
// windows hold. It reads and moves the same selection as the strip
// (SwitcherController); only the drawing differs.
CortetsuPopupSurface {
    id: root

    required property var controller
    // The window's width: the panel never exceeds it.
    required property real maxWidth

    // ponytail: the view's own measures, like the strip's card width; no
    // token holds a launcher-sized tile. Revisit if a third grid view appears.
    readonly property int tile: 80
    readonly property int iconPx: 48
    readonly property int gap: CortetsuDesign.spacingCompact
    readonly property int pad: CortetsuDesign.spacingStandard
    readonly property int step: root.tile + root.gap
    readonly property int count: root.controller.entries.length
    // Ten to a row at most, fewer on a narrow screen; three rows in view,
    // the rest scrolls to keep the selection in sight.
    readonly property int columns: Math.max(1, Math.min(10, root.count,
        Math.floor((root.maxWidth - 2 * CortetsuDesign.spacingSpacious - 2 * root.pad + root.gap) / root.step)))
    readonly property int rowsInView: Math.max(1, Math.min(3, Math.ceil(root.count / root.columns)))
    // Wide enough for a title even with one window.
    readonly property real panelWidth: Math.min(root.maxWidth - 2 * CortetsuDesign.spacingSpacious,
        Math.max(root.columns * root.step - root.gap + 2 * root.pad, 360))
    readonly property var selected: root.controller.selected
    // Up and down move a row (SwitcherController, "row").
    readonly property int rowLength: root.columns

    implicitWidth: root.panelWidth
    implicitHeight: root.pad + grid.height + CortetsuDesign.spacingCompact + caption.implicitHeight + root.pad
    popupRadius: CortetsuDesign.radiusSurface

    Component.onCompleted: root.controller.view = root
    Component.onDestruction: if (root.controller.view === root) root.controller.view = null

    // Centres of the tiles in view, in window coordinates (`switcher inspect`,
    // which calls them cards for both views).
    function cardCentres(): var {
        const centres = [];
        for (let position = 0; position < root.count; ++position) {
            const item = grid.itemAtIndex(position);
            // A row scrolled out of the view keeps its delegate for a while.
            const top = item ? item.y - grid.contentY : -1;
            if (item && top >= 0 && top + item.height <= grid.height + 1) {
                const point = item.mapToItem(null, item.width / 2, item.height / 2);
                centres.push({ index: position, x: Math.round(point.x), y: Math.round(point.y) });
            }
        }
        return centres;
    }

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Cambiar de ventana")

    NumberAnimation on opacity {
        from: 0
        to: 1
        duration: CortetsuDesign.motionSummonMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: CortetsuDesign.easeOut
    }

    // Clicks on the padding stay here instead of reaching the window's
    // click-outside; the tiles sit above it.
    MouseArea {
        anchors.fill: parent
    }

    GridView {
        id: grid

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.pad
        // A cell is a tile and the gap after it; the last gap is outside.
        width: root.columns * root.step
        height: root.rowsInView * root.step - root.gap
        cellWidth: root.step
        cellHeight: root.step
        clip: true
        interactive: false
        cacheBuffer: 0
        currentIndex: root.controller.index
        highlightFollowsCurrentItem: true
        highlightMoveDuration: grid.settled ? CortetsuDesign.motionStandardMs : 0
        model: ScriptModel {
            values: root.controller.entries
            objectProp: "address"
        }

        // The selection in sight: on every move, and once the windows arrive
        // (the index is set before the model fills, as with Shift+Alt+Tab
        // opening on the last window).
        function reveal(): void {
            grid.positionViewAtIndex(Math.max(0, grid.currentIndex), GridView.Contain);
        }
        onCurrentIndexChanged: grid.reveal()
        onCountChanged: grid.reveal()

        // The first layout is placed, not animated.
        property bool settled: false
        // After the first layout. A Timer, not Qt.callLater: it dies with the
        // view, and the Settings previews are built and dropped with the page.
        Timer {
            running: true
            interval: 0
            onTriggered: {
                grid.reveal();
                grid.settled = true;
            }
        }

        highlight: Rectangle {
            width: root.tile
            height: root.tile
            radius: CortetsuDesign.radiusMedium
            color: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.96)
            border.width: 2
            border.color: CortetsuDesign.colorIndicator
        }

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool current: cell.index === root.controller.index
            readonly property string appTitle: cell.modelData.class.length > 0 ? cell.modelData.class : cell.modelData.title

            width: root.tile
            height: root.tile

            Accessible.role: Accessible.ListItem
            Accessible.name: qsTr("%1, %2").arg(cell.appTitle).arg(cell.modelData.title)
            Accessible.selected: cell.current
            Accessible.focusable: false

            Image {
                anchors.centerIn: parent
                width: root.iconPx
                height: root.iconPx
                source: Icons.getAppIcon(cell.modelData.class, "application-x-executable")
                sourceSize.width: root.iconPx * 2
                sourceSize.height: root.iconPx * 2
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }

            // The workspace, bottom left.
            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: CortetsuDesign.spacingUnit
                height: 18
                width: Math.max(18, workspace.implicitWidth + CortetsuDesign.spacingCompact)
                radius: height / 2
                color: Qt.alpha(CortetsuDesign.colorSurface, 0.94)
                border.width: 1
                border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.8)

                CortetsuText {
                    id: workspace
                    anchors.centerIn: parent
                    text: Logic.workspaceBadge(cell.modelData)
                    textSize: CortetsuTypography.labelSmallPx
                }
            }

            // Urgency, or sound, top right: a dot, as small as it can read.
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: CortetsuDesign.spacingCompact
                visible: cell.modelData.urgent || cell.modelData.audio
                width: 10
                height: 10
                radius: width / 2
                color: cell.modelData.urgent ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary
                // Outlined, so it reads on the highlight too.
                border.width: 2
                border.color: CortetsuDesign.colorSurface
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.controller.activate(cell.index)
            }
        }
    }

    // The selected window: its title, then its app, workspace and monitor.
    Column {
        id: caption

        x: root.pad
        y: grid.y + grid.height + CortetsuDesign.spacingCompact
        width: root.width - 2 * root.pad
        spacing: CortetsuDesign.spacingUnit

        CortetsuText {
            objectName: "switcherTitle"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.selected ? (root.selected.title.length > 0 ? root.selected.title : root.selected.class) : ""
            textSize: CortetsuTypography.bodyPx
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        CortetsuText {
            objectName: "switcherDetail"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: !root.selected ? "" : [
                root.selected.class,
                qsTr("Escritorio %1").arg(Logic.workspaceBadge(root.selected)),
                root.selected.monitor !== root.controller.focusedMonitor ? root.selected.monitor : "",
                root.selected.urgent ? qsTr("pide atención") : "",
                root.selected.audio ? qsTr("con sonido") : ""
            ].filter(part => part.length > 0).join(" · ")
            textSize: CortetsuTypography.labelSmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            elide: Text.ElideRight
        }
    }

    SwitcherWheel {
        anchors.fill: parent
        controller: root.controller
    }
}
