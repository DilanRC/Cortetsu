pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Wayland
import "../../theme"
import "../../utils"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography
import "SwitcherLogic.js" as Logic
import "../WindowPrivacy.js" as WindowPrivacy

// One window in the strip: a still capture (taken when the card appears,
// released with it), the app icon, title and class, and the badges the
// switcher promises: workspace, monitor when it is not the one in focus,
// urgency and sound. Transparent itself: the strip's highlight is the card's
// background, so there is no card inside a card.
Item {
    id: root

    // ScriptModel hands each delegate its record.
    required property var modelData
    required property int index
    required property string focusedMonitor
    property bool selected: false
    // False for cards outside the nine in view: no capture is requested.
    property bool captured: true

    signal activated

    readonly property string appTitle: root.modelData.class.length > 0 ? root.modelData.class : root.modelData.title
    readonly property url iconSource: Icons.getAppIcon(root.modelData.class, "application-x-executable")
    readonly property string monitorBadge: root.modelData.monitor !== root.focusedMonitor ? root.modelData.monitor : ""
    readonly property color ink: root.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
    readonly property color inkMuted: root.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceMuted

    Accessible.role: Accessible.ListItem
    Accessible.name: qsTr("%1, %2").arg(root.appTitle).arg(root.modelData.title)
    Accessible.description: [
        qsTr("Escritorio %1").arg(Logic.workspaceBadge(root.modelData)),
        root.monitorBadge.length > 0 ? qsTr("Monitor %1").arg(root.monitorBadge) : "",
        root.modelData.urgent ? qsTr("Pide atención") : "",
        root.modelData.audio ? qsTr("Reproduce sonido") : ""
    ].filter(part => part.length > 0).join(", ")
    Accessible.selected: root.selected
    Accessible.focusable: false

    Item {
        id: thumb
        x: CortetsuDesign.spacingCompact
        y: CortetsuDesign.spacingCompact
        width: root.width - 2 * CortetsuDesign.spacingCompact
        height: 96

        Rectangle {
            anchors.fill: parent
            radius: CortetsuDesign.radiusSmall
            color: Qt.alpha(CortetsuDesign.colorSumi, 0.5)
            border.width: 1
            border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.6)
        }

        // A frame of the window, shaped like it, fading in once it arrives.
        // Without one (no capture, or not asked) the icon stands in.
        ScreencopyView {
            id: shot
            anchors.centerIn: parent
            captureSource: root.captured ? WindowPrivacy.source(root.modelData.client, CortetsuConfig.privateApps) : null // qmllint disable unresolved-type
            live: false
            opacity: shot.hasContent ? 1 : 0
            constraintSize.width: thumb.width - 4
            constraintSize.height: thumb.height - 4

            Behavior on opacity {
                NumberAnimation {
                    duration: CortetsuDesign.motionFastMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: CortetsuDesign.easeOut
                }
            }
        }

        Image {
            anchors.centerIn: parent
            visible: !shot.hasContent
            width: 40
            height: 40
            source: root.iconSource
            sourceSize.width: 64
            sourceSize.height: 64
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }

        // Workspace, and the monitor when it is another one.
        Row {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: CortetsuDesign.spacingUnit
            spacing: CortetsuDesign.spacingUnit

            Rectangle {
                height: 18
                width: Math.max(18, wsLabel.implicitWidth + 10)
                radius: height / 2
                color: Qt.alpha(CortetsuDesign.colorSurface, 0.94)
                border.width: 1
                border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.8)

                CortetsuText {
                    id: wsLabel
                    anchors.centerIn: parent
                    text: Logic.workspaceBadge(root.modelData)
                    textSize: CortetsuTypography.labelSmallPx
                }
            }

            Rectangle {
                visible: root.monitorBadge.length > 0
                height: 18
                width: monitorLabel.implicitWidth + 10
                radius: height / 2
                color: Qt.alpha(CortetsuDesign.colorSurface, 0.94)
                border.width: 1
                border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.8)

                CortetsuText {
                    id: monitorLabel
                    anchors.centerIn: parent
                    text: root.monitorBadge
                    textSize: CortetsuTypography.labelSmallPx
                }
            }
        }

        // Sound and urgency, top right.
        Row {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: CortetsuDesign.spacingUnit
            spacing: CortetsuDesign.spacingUnit

            Rectangle {
                visible: root.modelData.audio
                width: 20
                height: 20
                radius: width / 2
                color: Qt.alpha(CortetsuDesign.colorSurface, 0.94)
                border.width: 1
                border.color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.8)

                CortetsuIcon {
                    anchors.centerIn: parent
                    text: "volume_up"
                    iconSize: CortetsuTypography.iconSmallPx
                }
            }

            Rectangle {
                visible: root.modelData.urgent
                width: 20
                height: 20
                radius: width / 2
                color: CortetsuDesign.colorVermillion

                CortetsuIcon {
                    anchors.centerIn: parent
                    text: "priority_high"
                    color: CortetsuDesign.colorWashi
                    iconSize: CortetsuTypography.iconSmallPx
                }
            }
        }
    }

    Row {
        x: CortetsuDesign.spacingCompact + 2
        y: thumb.y + thumb.height + CortetsuDesign.spacingCompact
        width: root.width - 2 * CortetsuDesign.spacingCompact - 4
        spacing: CortetsuDesign.spacingCompact

        Image {
            width: 28
            height: 28
            anchors.verticalCenter: parent.verticalCenter
            source: root.iconSource
            sourceSize.width: 56
            sourceSize.height: 56
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }

        Column {
            width: parent.width - 28 - CortetsuDesign.spacingCompact
            anchors.verticalCenter: parent.verticalCenter

            CortetsuText {
                width: parent.width
                text: root.modelData.title.length > 0 ? root.modelData.title : root.appTitle
                color: root.ink
                textSize: CortetsuTypography.labelMediumPx
                elide: Text.ElideRight
            }

            CortetsuText {
                width: parent.width
                text: root.appTitle
                color: root.inkMuted
                textSize: CortetsuTypography.labelSmallPx
                elide: Text.ElideRight
            }
        }
    }

    // Hover does not select; only a click acts.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
