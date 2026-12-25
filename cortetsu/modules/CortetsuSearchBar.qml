import QtQuick
import QtQuick.Controls
import "../theme"
import "CortetsuTypography.js" as CortetsuTypography

TextField {
    id: root
    // Without it a field falls back to the monospace system font.
    font.family: CortetsuDesign.fontUi

    property alias searchIcon: root
    property alias bg: root
    property bool compact: false
    // A field that adds instead of searching says so.
    property string glyph: "search"

    implicitHeight: compact ? 38 : 52
    leftPadding: compact ? 38 : 48
    rightPadding: text.length > 0
        ? (compact ? 38 : 46)
        : CortetsuDesign.spacingComfortable
    topPadding: compact ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
    bottomPadding: compact ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
    color: CortetsuDesign.colorOnSurface
    placeholderTextColor: CortetsuDesign.colorOnSurfaceVariant
    selectionColor: Qt.alpha(CortetsuDesign.colorPrimary, 0.56)
    selectedTextColor: CortetsuDesign.colorWashi
    font.pixelSize: CortetsuConfig.textPx(compact ? CortetsuTypography.bodyPx : CortetsuTypography.bodyLargePx)
    selectByMouse: true

    CortetsuIcon {
        anchors.left: parent.left
        anchors.leftMargin: compact ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
        anchors.verticalCenter: parent.verticalCenter
        text: root.glyph
        iconSize: compact ? CortetsuTypography.iconSmallPx : CortetsuTypography.iconMediumPx
        color: root.activeFocus
            ? CortetsuDesign.colorOnSurface
            : CortetsuDesign.colorOnSurfaceVariant
    }

    Item {
        anchors.right: parent.right
        anchors.rightMargin: CortetsuDesign.spacingCompact
        anchors.verticalCenter: parent.verticalCenter
        width: compact ? 28 : 34
        height: compact ? 28 : 34
        visible: root.text.length > 0

        CortetsuSurface {
            anchors.fill: parent
            radiusValue: CortetsuDesign.radiusPill
            baseColor: clearMouse.containsMouse
                ? CortetsuDesign.colorSurfaceGlassStrong
                : "transparent"
            outlined: false
        }

        CortetsuIcon {
            anchors.centerIn: parent
            text: "close"
            iconSize: compact ? CortetsuTypography.labelMediumPx : CortetsuTypography.iconSmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }

        MouseArea {
            id: clearMouse
            anchors.fill: parent
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Borrar el texto")
            Accessible.onPressAction: root.clear()
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.clear();
                root.forceActiveFocus();
            }
        }
    }

    background: CortetsuSurface {
        radiusValue: compact ? CortetsuDesign.radiusSmall : CortetsuDesign.radiusLarge
        baseColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.96)
            : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.78)
        outlineColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorPrimary, 0.72)
            : root.hovered
                ? Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.34)
                : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.16)
        outlined: true
        focused: false

        Behavior on baseColor {
            ColorAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }
}
