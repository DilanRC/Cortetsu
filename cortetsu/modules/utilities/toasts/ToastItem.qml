import QtQuick
import "../../../components"
import "../.."
import "../../../theme"

CortetsuSurface {
    id: root

    required property var toast
    signal dismissed()
    property bool hovered: false
    readonly property bool urgent: toast.type === 2

    implicitHeight: body.implicitHeight + CortetsuDesign.spacingStandard * 2
    width: parent ? parent.width : implicitWidth
    height: implicitHeight
    radiusValue: CortetsuDesign.radiusMedium
    baseColor: root.urgent
        ? Qt.alpha(CortetsuDesign.colorVermillion, 0.10)
        : Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.94)
    outlined: true
    focus: false
    activeFocusOnTab: true
    focused: root.activeFocus
    pressed: toastMouse.pressed
    outlineColor: root.activeFocus
        ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
        : root.urgent
            ? Qt.alpha(CortetsuDesign.colorVermillion, 0.48)
            : Qt.alpha(CortetsuDesign.colorOutlineVariant, root.hovered ? 0.40 : 0.24)
    // Keep the toast hitbox and stack geometry stable. Hover and press feedback
    // is carried by CortetsuSurface color/outline state instead of transforming
    // the root item beneath the pointer.
    scale: 1

    // A toast says one thing and goes. Urgency is its tone (wash, outline
    // and icon), not a fourth mark on the edge.
    Accessible.role: Accessible.AlertMessage
    Accessible.name: root.toast.title
    Accessible.description: root.toast.message ?? ""

    Row {
        id: body
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingStandard

        CortetsuIconBadge {
            width: 36
            height: 36
            anchors.verticalCenter: parent.verticalCenter
            icon: root.toast.icon || "info"
            iconSize: CortetsuDesign.iconMediumPx
            tone: root.urgent ? CortetsuDesign.colorVermillion : CortetsuDesign.colorIndicator

            CortetsuRoundedImage {
                objectName: "toastImage"
                anchors.fill: parent
                radius: parent.radius
                visible: status === Image.Ready
                source: root.toast.image ?? ""
            }
        }

        Column {
            width: Math.max(0, parent.width - 36 - parent.spacing)
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit

            CortetsuText {
                width: parent.width
                text: root.toast.title
                textSize: CortetsuDesign.bodyPx
                font.weight: Font.DemiBold
                color: CortetsuDesign.colorOnSurface
                elide: Text.ElideRight
            }

            CortetsuText {
                width: parent.width
                visible: text.length > 0
                text: root.toast.message ?? ""
                textSize: CortetsuDesign.bodySmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                maximumLineCount: 3
                elide: Text.ElideRight
                wrapMode: Text.Wrap
            }
        }
    }

    MouseArea {
        id: toastMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onPressed: root.forceActiveFocus()
        onClicked: root.dismissed()
    }

    Keys.onEnterPressed: root.dismissed()
    Keys.onReturnPressed: root.dismissed()
    Keys.onSpacePressed: root.dismissed()
    Keys.onEscapePressed: root.dismissed()

    Timer {
        interval: 5000
        running: !root.hovered && !root.activeFocus
        onTriggered: root.dismissed()
    }
}
