import QtQuick
import "../theme"
import "../modules/CortetsuTypography.js" as CortetsuTypography

Item {
    id: root

    // Reusable controls must not steal keyboard focus while an overlay is
    // being constructed. Focus is assigned by Tab traversal or on click.
    focus: false
    enabled: !disabled
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: root.label.length > 0 ? root.label : root.tooltipText
    Accessible.description: root.label.length > 0 ? root.tooltipText : ""
    Accessible.focusable: !root.disabled
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: if (!root.disabled) root.clicked()

    property string label
    property string icon
    property bool active: false
    property bool danger: false
    property bool disabled: false
    property bool compact: false
    // Chips, filters and categories are pills in every theme; plain
    // actions keep Kurogane's machined corners.
    property bool pill: false
    property string tooltipText: ""
    readonly property alias hovered: mouse.containsMouse
    signal clicked()

    // The current choice of a group can be off. Its dimmed accent would leave
    // the text on it unreadable, so it wears the selected-row pair instead.
    readonly property bool held: root.active && root.disabled && !root.danger

    implicitWidth: row.implicitWidth + CortetsuDesign.spacingStandard * 2
    implicitHeight: compact ? 32 : CortetsuDesign.controlHeight
    opacity: disabled ? 0.5 : 1
    property real visualScale: mouse.pressed
        ? CortetsuDesign.pressScale
        : mouse.containsMouse
            ? 1.008
            : 1
    // Keep the hitbox and layout bounds stable. Only the painted surface and
    // content receive the hover/press transform, so dense rows cannot lose
    // hover when the pointer rests on an edge.
    scale: 1

    Behavior on visualScale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    // Held down, the pill squares up to a small corner and springs back on
    // release. At rest nothing moves; reduced motion makes the change instant.
    readonly property real restRadius: CortetsuDesign.materialStyle === 2 && !root.pill
        ? CortetsuDesign.radiusSmall : Math.min(CortetsuDesign.radiusPill, height / 2)
    property real shapeRadius: mouse.pressed ? Math.min(restRadius, CortetsuDesign.radiusSmall) : restRadius
    Behavior on shapeRadius {
        enabled: mouse.pressed || mouse.containsMouse
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    CortetsuSurface {
        objectName: "buttonSurface"
        anchors.fill: parent
        // Kurogane's buttons are machined, not rounded.
        radiusValue: root.shapeRadius
        active: root.active
        danger: root.danger
        disabled: root.disabled
        focused: root.activeFocus
        baseColor: root.danger
            ? Qt.alpha(CortetsuDesign.colorVermillion, 0.08)
            : root.active
                ? (root.held ? CortetsuDesign.colorPrimaryContainer : CortetsuDesign.colorPrimary)
                : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.86)
        activeColor: root.danger ? CortetsuDesign.colorVermillion
            : root.held ? CortetsuDesign.colorPrimaryContainer : CortetsuDesign.colorIndigo
        hoverColor: root.danger
            ? Qt.alpha(CortetsuDesign.colorVermillion, 0.14)
            : root.active
                ? Qt.lighter(CortetsuDesign.colorPrimary, 1.08)
                : CortetsuDesign.colorSurfaceGlassStrong
        outlined: !root.active || root.danger
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        scale: root.visualScale
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: CortetsuDesign.spacingCompact
        scale: root.visualScale

        CortetsuIcon {
            visible: root.icon.length > 0
            text: root.icon
            iconSize: root.compact
                ? CortetsuTypography.iconSmallPx
                : CortetsuTypography.iconMediumPx
            color: root.danger
                ? CortetsuDesign.dangerText
                : root.held
                    ? CortetsuDesign.colorOnPrimaryContainer
                    : root.active
                        ? CortetsuDesign.colorOnPrimary
                        : CortetsuDesign.colorOnSurface
            anchors.verticalCenter: parent.verticalCenter
        }

        CortetsuText {
            visible: root.label.length > 0
            text: root.label
            textSize: root.compact
                ? CortetsuTypography.labelMediumPx
                : CortetsuTypography.bodyPx
            color: root.danger
                ? CortetsuDesign.dangerText
                : root.held
                    ? CortetsuDesign.colorOnPrimaryContainer
                    : root.active
                        ? CortetsuDesign.colorOnPrimary
                        : CortetsuDesign.colorOnSurface
            font.weight: root.active ? Font.DemiBold : Font.Normal
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.disabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.forceActiveFocus()
        onClicked: root.clicked()
    }

    CortetsuTooltip {
        target: root
        hovered: mouse.containsMouse
        focused: root.activeFocus
        text: root.tooltipText
    }

    Keys.onEnterPressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
}
