pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var wifi: ConnectivityWifi
    readonly property var bluetooth: ConnectivityBluetooth
    readonly property var vpn: VPN
    readonly property string internetLabel: wifi.connectivity === "full" ? qsTr("Acceso a Internet")
        : wifi.connectivity === "limited" ? qsTr("Conectividad limitada")
        : wifi.connectivity === "portal" ? qsTr("Portal cautivo")
        : wifi.connectivity === "none" ? qsTr("Sin acceso a Internet") : qsTr("Internet sin comprobar")

    // A network that asks to sign in with the browser. NetworkManager finds out
    // by asking for the page it has configured; the same page, opened, is the
    // one the network replaces with its own.
    readonly property bool portal: wifi.connectivity === "portal"
    onPortalChanged: portal ? portalNotice.restart() : portalNotice.stop()
    function openPortal(): void { portalPage.running = true; }

    // Some networks say "portal" for a moment while they connect.
    Timer {
        id: portalNotice
        interval: 1500
        // The button is answered by NotifData.
        onTriggered: Quickshell.execDetached(["busctl", "--user", "--", "call", "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications", "Notify", "susssasa{sv}i", "Cortetsu", "0", "network-wireless-hotspot-symbolic", qsTr("Esta red pide iniciar sesión"),
            qsTr("%1 no da Internet hasta que entres en su página").arg(root.wifi.active?.ssid || qsTr("La red")),
            "2", "cortetsu-portal:open", qsTr("Abrir la página"), "0", "-1"])
    }
    // startup inventory: cortetsu:connectivity-portal
    Process {
        id: portalPage
        command: ["busctl", "--json=short", "get-property", "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
            "org.freedesktop.NetworkManager", "ConnectivityCheckUri"]
        stdout: StdioCollector { id: portalAddress }
        onExited: {
            let address = "";
            try { address = JSON.parse(portalAddress.text).data; } catch (error) {}
            if (/^https?:\/\//.test(address))
                CortetsuProcessLauncher.openUri(address);
            else
                CortetsuToaster.toast(qsTr("No se pudo abrir la página"), qsTr("NetworkManager no dice qué página comprueba"), "wifi_off", 1);
        }
    }
    Connections {
        target: root.wifi
        function onOperationChanged(): void {
            const op = root.wifi.operation;
            if (op.kind === "connect" && op.state === "connected")
                CortetsuToaster.toast(qsTr("Red conectada"), op.target.ssid || root.wifi.activeNetwork?.name || "", "wifi");
        }
    }
    Connections {
        target: root.bluetooth
        function onOperationChanged(): void {
            const op = root.bluetooth.operation;
            if (op.kind === "connect" && op.state === "succeeded" && op.target?.connected)
                CortetsuToaster.toast(qsTr("Bluetooth conectado"), op.target.name, "bluetooth_connected");
        }
    }
}
