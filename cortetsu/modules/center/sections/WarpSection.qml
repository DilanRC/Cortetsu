pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../settings/controls"

// One big switch and the mode, as the client has it. Both ask before touching
// the network, and turning the section on touches nothing.
CenterPage {
    id: root

    readonly property var warp: status.data
    readonly property bool on: warp?.connected === true
    readonly property var modes: [
        { value: "warp", label: "WARP" }, { value: "doh", label: qsTr("Solo DNS (HTTPS)") }, { value: "dot", label: qsTr("Solo DNS (TLS)") },
        { value: "warp+doh", label: qsTr("WARP y DNS (HTTPS)") }, { value: "warp+dot", label: qsTr("WARP y DNS (TLS)") }, { value: "proxy", label: qsTr("Proxy local") }, { value: "tunnel_only", label: qsTr("Solo túnel") }
    ]
    client: status
    function focusFirst(): void { toggle.forceActiveFocus(); }

    CenterClient { id: status; center: root.center; section: "warp"; freshFor: 10; args: ["warp", "status"] }
    CenterWaiting { center: root.center; client: status }

    Column {
        visible: status.ready
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(0, (parent.height - implicitHeight) / 3)
        width: Math.min(520, parent.width)
        spacing: CortetsuDesign.spacingSection
        CortetsuSurface {
            id: toggle
            objectName: "warpToggle"
            readonly property string action: !root.warp?.registered ? qsTr("Registrar este equipo") : root.on ? qsTr("Desconectar") : qsTr("Conectar")
            function press(): void {
                if (!root.warp.registered) return root.center.login("warp-cli registration new");
                root.center.plan(["warp", root.on ? "disconnect" : "connect"], { label: action, icon: root.on ? "link_off" : "link", section: "warp", danger: root.on, text: root.on ? qsTr("WARP desconectado") : qsTr("WARP conectado") });
            }
            anchors.horizontalCenter: parent.horizontalCenter
            width: 176
            height: 88
            radiusValue: height / 2
            outlined: true
            active: root.on
            focused: activeFocus
            hovered: press.containsMouse
            pressed: press.pressed
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.checked: root.on
            Accessible.name: qsTr("WARP: %1").arg(action)
            Accessible.onPressAction: toggle.press()
            Keys.onReturnPressed: toggle.press()
            Keys.onSpacePressed: toggle.press()
            Rectangle {
                width: 68
                height: 68
                radius: height / 2
                y: 10
                x: root.on ? parent.width - width - 10 : 10
                color: root.on ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
                Behavior on x { NumberAnimation { duration: CortetsuDesign.motionStandardMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut } }
                CortetsuIcon { anchors.centerIn: parent; text: root.on ? "vpn_lock" : "link_off"; iconSize: CortetsuTypography.iconLargePx; color: root.on ? CortetsuDesign.colorPrimaryContainer : CortetsuDesign.colorSurface }
            }
            MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: { toggle.forceActiveFocus(); toggle.press(); } }
        }
        Column {
            width: parent.width
            CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: !root.warp?.registered ? qsTr("Sin registrar") : root.on ? qsTr("Conectado") : qsTr("Desconectado"); textSize: CortetsuTypography.displaySmallPx; font.weight: Font.DemiBold }
            CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: [root.warp?.registered ? root.on ? qsTr("Pulsa para desconectar") : qsTr("Pulsa para conectar") : qsTr("Pulsa para registrar este equipo"), root.warp?.account ? qsTr("cuenta %1").arg(root.warp.account) : ""].filter(part => part).join(" · "); color: CortetsuDesign.colorOnSurfaceVariant }
        }
        Column {
            visible: root.warp?.registered === true
            width: parent.width
            CenterHeading { label: qsTr("Modo") }
            Repeater {
                model: root.modes
                CenterRow {
                    required property var modelData
                    width: parent.width
                    implicitHeight: 44
                    activeFocusOnTab: true
                    icon: root.warp?.mode === modelData.value ? "radio_button_checked" : "radio_button_unchecked"
                    title: modelData.label
                    selected: root.warp?.mode === modelData.value
                    Accessible.role: Accessible.RadioButton
                    Keys.onReturnPressed: clicked()
                    Keys.onSpacePressed: clicked()
                    onClicked: if (!selected) root.center.plan(["warp", "mode", modelData.value], { label: qsTr("Cambiar el modo"), icon: "tune", section: "warp", text: qsTr("WARP en modo %1").arg(modelData.label) })
                }
            }
        }
    }
}
