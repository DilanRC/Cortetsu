pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import "../../utils"
import ".."
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../WindowPrivacy.js" as WindowPrivacy

Item {
    id: root

    required property var client
    required property ShellScreen screen
    required property bool selected
    required property bool overviewVisible
    // live | snapshot | icon (OverviewStyle.js)
    property string previewMode: "snapshot"
    property bool hoverLift: true

    signal activate(var client)
    signal closeRequested(var client)
    signal toggleFloatingRequested(var client)
    signal selectRequested(var client)

    Accessible.role: Accessible.ListItem
    Accessible.name: root.title
    Accessible.selected: root.selected
    Accessible.onPressAction: root.activate(root.client)

    readonly property string address:
        client?.lastIpcObject?.address ?? ""

    readonly property string className:
        client?.lastIpcObject?.class ?? ""

    readonly property string title: WindowPrivacy.title(className,
        client?.title ?? client?.lastIpcObject?.title ?? className,
        CortetsuConfig.privateApps, qsTr("Ventana privada"))

    readonly property int workspaceId:
        client?.workspace?.id ?? 0

    readonly property string workspaceName:
        client?.workspace?.name ?? ""

    readonly property string monitorName:
        client?.monitor?.name ?? ""

    readonly property var nativeSize:
        client?.lastIpcObject?.size ?? [16, 9]

    readonly property real windowAspect: {
        const w = Number(nativeSize?.[0] ?? 16);
        const h = Number(nativeSize?.[1] ?? 9);

        if (!Number.isFinite(w) ||
            !Number.isFinite(h) ||
            w <= 0 ||
            h <= 0)
            return 16 / 9;

        return Math.max(0.65, Math.min(2.4, w / h));
    }

    readonly property url iconSource:
        Icons.getAppIcon(className, "application-x-executable")

    /*
     * The preview follows the actual window aspect ratio instead of forcing
     * every application into the same 16:9 box.
     */
    readonly property real previewHeight:
        Math.max(
            185,
            Math.min(
                365,
                width / windowAspect
            )
        )

    implicitHeight: previewHeight + 60

    opacity: pointer.drag.active ? 0.55 : 1
    property real visualScale: !hoverLift ? 1 : selected ? 1.018 : pointer.containsMouse ? 1.008 : 1
    // Keep the card's grid cell, drag source and pointer target stable. The
    // depth cue is applied to painted layers below instead of the root item.
    scale: 1

    Behavior on visualScale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Rectangle {
        id: cardBg

        anchors.fill: parent
        scale: root.visualScale

        radius: CortetsuDesign.radiusLarge

        color:
            root.selected
                ? Qt.alpha(
                    CortetsuDesign.colorSecondaryContainer,
                    0.96
                )
                : pointer.containsMouse
                    ? Qt.alpha(
                        CortetsuDesign.colorSurfaceHigh,
                        0.96
                    )
                    : Qt.alpha(
                        CortetsuDesign.colorSurfaceHigh,
                        0.93
                    )

        border.width: root.selected ? 2 : 1

        border.color:
            root.selected
                ? CortetsuDesign.colorPrimary
                : Qt.alpha(
                    CortetsuDesign.colorOutlineVariant,
                    0.82
                )

        Behavior on color {
            ColorAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }

    Rectangle {
        id: preview
        clip: true
        scale: root.visualScale

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        anchors.topMargin: CortetsuDesign.spacingCompact
        anchors.leftMargin: CortetsuDesign.spacingCompact
        anchors.rightMargin: CortetsuDesign.spacingCompact

        implicitHeight: root.previewHeight

        radius: CortetsuDesign.radiusMedium

        color:
            CortetsuDesign.colorSurface

        Image {
            anchors.centerIn: parent

            width: Math.min(72, parent.width * 0.18)
            height: width

            source: root.iconSource
            // Decoded at the size it is drawn times the pixel ratio (at least
            // 2x); the icon provider stays synchronous (KIconLoader). The
            // second icon below follows the same rule.
            readonly property int decodePx: Math.ceil(width * Math.max(2, Screen.devicePixelRatio))
            sourceSize: Qt.size(decodePx, decodePx)

            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true

            // Without a capture the icon is the preview.
            opacity: root.previewMode === "icon" ? 0.9 : 0.22
        }

        Rectangle {
            z: 10

            anchors.top: parent.top
            anchors.left: parent.left

            anchors.topMargin: CortetsuDesign.spacingCompact
            anchors.leftMargin: CortetsuDesign.spacingCompact

            implicitWidth: selectedRow.implicitWidth + CortetsuDesign.spacingCompact * 2
            implicitHeight: 28

            radius: height / 2
            color: CortetsuDesign.colorSecondaryContainer
            border.width: 1
            border.color: CortetsuDesign.colorPrimary
            visible: root.selected

            Row {
                id: selectedRow
                anchors.centerIn: parent
                spacing: CortetsuDesign.spacingUnit

                CortetsuIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "check_circle"
                    color: CortetsuDesign.colorOnSecondaryContainer
                    iconSize: CortetsuTypography.iconSmallPx
                }

                CortetsuText {
                    id: selectedLabel
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Seleccionada")
                    color: CortetsuDesign.colorOnSecondaryContainer
                    textSize: CortetsuTypography.labelSmallPx
                }
            }
        }

        // Constrain the ScreencopyView using the client's real size.
        ScreencopyView {
            anchors.centerIn: parent

            visible: root.previewMode !== "icon"
            captureSource:
                root.overviewVisible && root.previewMode !== "icon" ? (root.client?.wayland ?? null) : null // qmllint disable unresolved-type

            // A moving copy costs a capture per frame for every card.
            live: root.previewMode === "live"

            constraintSize.width:
                Math.min(
                    preview.width,
                    preview.height * root.windowAspect
                )

            constraintSize.height:
                Math.min(
                    preview.height,
                    preview.width / root.windowAspect
                )
        }

        /*
         * Workspace/monitor badge. One compact badge is enough; the overview
         * no longer repeats workspace headings around every row of cards.
         */
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom

            anchors.leftMargin: CortetsuDesign.spacingCompact
            anchors.bottomMargin: CortetsuDesign.spacingCompact

            implicitWidth:
                workspaceLabel.implicitWidth + 16

            implicitHeight:
                workspaceLabel.implicitHeight + 8

            radius: height / 2

            color:
                Qt.alpha(
                    CortetsuDesign.colorSurface,
                    0.92
                )

            border.width: 1
            border.color:
                Qt.alpha(
                    CortetsuDesign.colorOutlineVariant,
                    0.75
                )

            CortetsuText {
                id: workspaceLabel

                anchors.centerIn: parent

                text:
                    root.workspaceName.startsWith("special:")
                        ? root.workspaceName
                        : `WS ${root.workspaceId} · ${root.monitorName}`

                textSize: CortetsuTypography.labelSmallPx

                color:
                    CortetsuDesign.colorOnSurface
            }
        }

        /*
         * Direct window actions appear only when useful.
         * The card-wide `pointer` area sits above this preview (z only orders
         * siblings), so it routes clicks on these buttons through actionAt().
         */
        Row {
            id: actions
            z: 20

            anchors.top: parent.top
            anchors.right: parent.right

            anchors.topMargin: CortetsuDesign.spacingCompact
            anchors.rightMargin: CortetsuDesign.spacingCompact

            spacing: CortetsuDesign.spacingCompact

            opacity:
                pointer.containsMouse || root.selected
                    ? 1
                    : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: CortetsuDesign.motionFastMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: CortetsuDesign.easeOut
                }
            }

            Rectangle {
                implicitWidth: CortetsuDesign.controlHeight
                implicitHeight: CortetsuDesign.controlHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: ToolTip.text
                Accessible.onPressAction: root.toggleFloatingRequested(root.client)

                radius: height / 2

                color:
                    floatMouse.containsMouse
                        ? CortetsuDesign.colorSecondaryContainer
                        : Qt.alpha(
                            CortetsuDesign.colorSurface,
                            0.94
                        )

                border.width: 1
                border.color:
                    activeFocus
                        ? CortetsuDesign.colorPrimary
                        : CortetsuDesign.colorOutlineVariant

                CortetsuIcon {
                    anchors.centerIn: parent

                    text:
                        root.client?.lastIpcObject?.floating
                            ? "select_window"
                            : "open_in_full"

                    iconSize: CortetsuTypography.iconMediumPx
                }

                MouseArea {
                    id: floatMouse

                    anchors.fill: parent
                    hoverEnabled: true

                    cursorShape:
                        Qt.PointingHandCursor

                    onPressed: parent.forceActiveFocus()

                    onClicked:
                        root.toggleFloatingRequested(
                            root.client
                        )
                }

                ToolTip.visible: floatMouse.containsMouse || parent.activeFocus
                ToolTip.text: root.client?.lastIpcObject?.floating
                    ? qsTr("Acoplar ventana")
                    : qsTr("Flotar ventana")
                ToolTip.delay: CortetsuDesign.motionDeliberateMs

                Keys.onEnterPressed:
                    root.toggleFloatingRequested(root.client)
                Keys.onReturnPressed:
                    root.toggleFloatingRequested(root.client)
                Keys.onSpacePressed:
                    root.toggleFloatingRequested(root.client)
            }

            Rectangle {
                implicitWidth: CortetsuDesign.controlHeight
                implicitHeight: CortetsuDesign.controlHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Cerrar %1").arg(root.title)
                Accessible.onPressAction: root.closeRequested(root.client)

                radius: height / 2

                color:
                    closeMouse.containsMouse
                        ? Qt.darker(CortetsuDesign.colorVermillion, 1.5)
                        : Qt.alpha(
                            CortetsuDesign.colorSurface,
                            0.94
                        )

                border.width: 1
                border.color:
                    closeMouse.containsMouse
                        ? CortetsuDesign.colorVermillion
                        : activeFocus
                            ? CortetsuDesign.colorPrimary
                            : CortetsuDesign.colorOutlineVariant

                CortetsuIcon {
                    anchors.centerIn: parent

                    text: "close"

                    color:
                        closeMouse.containsMouse
                            ? CortetsuDesign.colorOnSurface
                            : CortetsuDesign.colorOnSurface

                    iconSize: CortetsuTypography.iconMediumPx
                }

                MouseArea {
                    id: closeMouse

                    anchors.fill: parent
                    hoverEnabled: true

                    cursorShape:
                        Qt.PointingHandCursor

                    onPressed: parent.forceActiveFocus()

                    onClicked:
                        root.closeRequested(
                            root.client
                        )
                }

                ToolTip.visible: closeMouse.containsMouse || parent.activeFocus
                ToolTip.text: qsTr("Cerrar ventana")
                ToolTip.delay: CortetsuDesign.motionDeliberateMs

                Keys.onEnterPressed:
                    root.closeRequested(root.client)
                Keys.onReturnPressed:
                    root.closeRequested(root.client)
                Keys.onSpacePressed:
                    root.closeRequested(root.client)
            }
        }
    }

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        scale: root.visualScale

        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.bottomMargin: CortetsuDesign.spacingCompact

        spacing: CortetsuDesign.spacingStandard

        Image {
            width: 30
            height: 30

            anchors.verticalCenter:
                parent.verticalCenter

            source: root.iconSource
            readonly property int decodePx: Math.ceil(width * Math.max(2, Screen.devicePixelRatio))
            sourceSize: Qt.size(decodePx, decodePx)

            fillMode:
                Image.PreserveAspectFit

            smooth: true
            mipmap: true
        }

        Column {
            width: parent.width - 40

            anchors.verticalCenter:
                parent.verticalCenter

            spacing: 0

            CortetsuText {
                width: parent.width

                text: root.title

                textSize: CortetsuTypography.bodyPx

                elide: Text.ElideRight
            }

            CortetsuText {
                width: parent.width

                text:
                    root.className

                textSize: CortetsuTypography.labelSmallPx

                color:
                    CortetsuDesign.colorOutline

                elide: Text.ElideRight
            }
        }
    }

    /*
     * Tiny drag source so the card remains laid out by Grid while being
     * dragged. Drop targets receive WindowCard as drag.source.
     */
    Item {
        id: dragPoint

        x: root.width / 2
        y: root.previewHeight / 2

        width: 1
        height: 1

        Drag.active: pointer.drag.active || dragHandler.active
        Drag.source: root
        Drag.keys: ["overview-window"]
        Drag.supportedActions: Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.hotSpot.x: 0
        Drag.hotSpot.y: 0
    }

    DragHandler {
        id: dragHandler
        target: dragPoint
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: {
            if (!active && dragPoint.Drag.active)
                dragPoint.Drag.drop();
        }
    }

    function actionAt(button: Item, x: real, y: real): bool {
        return actions.opacity > 0 && button.contains(button.mapFromItem(pointer, x, y));
    }

    MouseArea {
        id: pointer

        z: 2

        anchors.fill: parent

        hoverEnabled: true

        acceptedButtons:
            Qt.LeftButton |
            Qt.MiddleButton |
            Qt.RightButton

        cursorShape:
            drag.active
                ? Qt.ClosedHandCursor
                : Qt.PointingHandCursor

        onEntered:
            root.selectRequested(root.client)

        onPressed:
            root.selectRequested(root.client)

        onClicked: event => {
            if (event.button === Qt.LeftButton && root.actionAt(closeMouse, event.x, event.y))
                root.closeRequested(root.client);
            else if (event.button === Qt.LeftButton && root.actionAt(floatMouse, event.x, event.y))
                root.toggleFloatingRequested(root.client);
            else if (event.button === Qt.LeftButton)
                root.activate(root.client);
            else if (event.button === Qt.MiddleButton)
                root.closeRequested(root.client);
            else if (event.button === Qt.RightButton)
                root.toggleFloatingRequested(root.client);
        }

        onReleased: {
            if (dragPoint.Drag.active)
                dragPoint.Drag.drop();

            Qt.callLater(() => {
                dragPoint.x = root.width / 2;
                dragPoint.y = root.previewHeight / 2;
            });
        }
    }
}
