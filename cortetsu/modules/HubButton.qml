import QtQuick
import "../components"
import "../theme"
import "CortetsuTypography.js" as CortetsuTypography
import "HubMetrics.js" as HubMetrics

Item {
    id: root

    // Status buttons are focusable, but never claim focus merely by loading.
    focus: false
    enabled: !disabled
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltip
    Accessible.focusable: !root.disabled
    Accessible.onPressAction: if (!root.disabled) root.clicked()

    property string icon: "circle"
    // A dim full glyph under `icon`, so a partial reading (two of three
    // Wi-Fi arcs) shows against the whole it is part of.
    property string iconTrack: ""
    property string imageSource: ""
    property string evolvingMarkPhase: ""
    property color evolvingMarkAccent: "transparent"
    property bool cropImage: false
    // `active`: a surface opened from this control is showing (filled).
    // `indicator`: a lasting state the control reports, such as a network
    // or a device connected (bright icon and a short mark, no fill), so a
    // row of connected things does not read as a row of open panels.
    property bool active: false
    property bool indicator: false
    property bool disabled: false
    property string tooltip: ""
    property bool tooltipOnHover: true
    property string tooltipPlacement: "above"
    property int buttonSize: 48
    property int iconSize: CortetsuTypography.iconMediumPx
    property color activeColor: Qt.alpha(CortetsuDesign.colorIndigo, 0.62)
    property color hoverColor: Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.92)
    property color iconColor: active || indicator || hovered || focusVisible
        ? CortetsuDesign.colorWashi
        : CortetsuDesign.colorMuted
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed
    // A press takes the keyboard focus, and the Hub keeps the keyboard after
    // a click, so a focus mark left there stayed over the Hub (the network
    // tooltip with its SSID) long after the pointer had gone. Only focus the
    // keyboard is using shows: the first key, or focus that came by keyboard.
    property bool pointerFocus: false
    readonly property bool focusVisible: activeFocus && !pointerFocus
    onActiveFocusChanged: if (!activeFocus) pointerFocus = false

    signal clicked()
    signal wheel(real delta)
    // Only a button that does something with the wheel keeps it; the rest
    // let it through to the Hub, which changes workspace.
    property bool takesWheel: false

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    width: implicitWidth
    height: implicitHeight
    property real visualScale: root.pressed
        ? 0.965
        : root.hovered
            ? CortetsuDesign.hoverScale
            : 1
    // Keep the MouseArea hitbox fixed. Scaling the root changes the
    // transformed hover bounds and can make the pointer oscillate at an icon
    // edge, especially while moving between adjacent status controls.
    scale: 1

    Behavior on visualScale {
        NumberAnimation {
            duration: root.pressed
                ? CortetsuDesign.motionInstantMs
                : CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    CortetsuSurface {
        anchors.fill: parent
        anchors.margins: HubMetrics.pillInset
        radiusValue: height / 2
        baseColor: "transparent"
        hoverColor: root.hoverColor
        activeColor: root.activeColor
        outlineColor: root.focusVisible
            ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
            : root.active
                ? Qt.alpha(CortetsuDesign.colorWashi, 0.22)
                : Qt.alpha(CortetsuDesign.colorMuted, 0.14)
        hovered: root.hovered
        pressed: root.pressed
        active: root.active
        focused: root.focusVisible
        disabled: root.disabled
        outlined: root.active
        scale: root.visualScale
    }

    CortetsuIcon {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.indicator && !root.active ? -1 : 0
        visible: root.iconTrack.length > 0 && root.imageSource.length === 0
        text: root.iconTrack
        color: Qt.alpha(root.iconColor, 0.28)
        iconSize: root.iconSize
        scale: root.visualScale
    }

    CortetsuIcon {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.indicator && !root.active ? -1 : 0
        visible: root.imageSource.length === 0 && root.evolvingMarkPhase.length === 0
        text: root.icon
        fill: root.active ? 1 : 0
        color: root.iconColor
        iconSize: root.iconSize
        scale: root.visualScale

        Behavior on color {
            ColorAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        Behavior on anchors.verticalCenterOffset {
            NumberAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }

    Image {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.indicator && !root.active ? -1 : 0
        visible: root.imageSource.length > 0 && root.evolvingMarkPhase.length === 0
        width: Math.round(root.buttonSize * 0.56)
        height: width
        source: root.imageSource
        sourceSize.width: 64
        sourceSize.height: 64
        asynchronous: false
        retainWhileLoading: true
        fillMode: root.cropImage ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        smooth: true
        mipmap: true
        opacity: root.hovered || root.active || root.focusVisible ? 1 : 0.86
        scale: root.visualScale

        Behavior on opacity {
            NumberAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        Behavior on anchors.verticalCenterOffset {
            NumberAnimation {
                duration: CortetsuDesign.motionFastMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }
    }

    CortetsuEvolvingMark {
        anchors.centerIn: parent
        visible: root.evolvingMarkPhase.length > 0
        // The brand mark is the identity anchor of the BottomHub launcher.
        // 56% left it visually weaker than the neighbouring app icons.
        width: Math.round(root.buttonSize * 0.68)
        height: width
        phase: root.evolvingMarkPhase
        accent: root.evolvingMarkAccent
        monochrome: true
        monochromeColor: root.iconColor
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: CortetsuDesign.spacingUnit
        visible: root.indicator
        // Focus arrives by keyboard, so the wider mark appears at once.
        width: root.focusVisible ? 20 : 16
        height: 2
        radius: height / 2
        color: CortetsuDesign.colorWashi
        opacity: root.disabled ? 0 : 0.9
    }

    CortetsuTooltip {
        target: root
        hovered: root.tooltipOnHover && root.hovered
        focused: root.focusVisible
        text: root.tooltip
        placement: root.tooltipPlacement
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.disabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: {
            root.pointerFocus = true;
            root.forceActiveFocus();
        }
        onClicked: root.clicked()
        onWheel: event => {
            event.accepted = root.takesWheel;
            if (root.takesWheel)
                root.wheel(event.angleDelta.y);
        }
    }

    // Keys emits these before onPressed and stops there, so each one also
    // brings the focus mark back.
    Keys.onPressed: event => {
        root.pointerFocus = false;
        event.accepted = false;
    }
    Keys.onEnterPressed: { root.pointerFocus = false; root.clicked(); }
    Keys.onReturnPressed: { root.pointerFocus = false; root.clicked(); }
    Keys.onSpacePressed: { root.pointerFocus = false; root.clicked(); }
}
