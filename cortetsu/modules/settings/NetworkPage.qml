pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import "../../components"
import "../../services"
import ".."
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "StableSelection.js" as Selection
import "network"
import "controls"

// Wi-Fi: the radio first, then the network you are on as the one protagonist
// block, the list that chooses it and, beside them, what can be read and done
// about the selection. Every block is as tall as what it holds, so one
// network does not open a page-high panel.
ColumnLayout {
    id: root
    objectName: "networkPage"
    spacing: CortetsuDesign.spacingSection


    required property var context

    readonly property var wifi: Connectivity.wifi
    readonly property string scanOwner: "settings-wifi-" + String(root)
    property bool showingProfiles: false
    // By who it is: the list changes order with every reading of the signal.
    // Until somebody chooses, it is the network in use.
    property string selectedKey: ""
    property int selectedAt: 0
    property bool chosen: false
    readonly property var listed: showingProfiles ? profiles : filteredNetworks
    readonly property int selectedIndex: Math.max(0, listed.findIndex(item => keyOf(item) === selectedKey))
    function keyOf(item: var): string { return item?.uuid ?? `${item?.device?.name ?? ""}\n${item?.name ?? ""}`; }
    function choose(index: int): void {
        if (index < 0 || index >= listed.length)
            return;
        chosen = true;
        selectedAt = index;
        selectedKey = keyOf(listed[index]);
    }
    function settle(): void {
        const active = chosen ? null : listed.find(item => item.connected);
        const now = Selection.settle(listed.map(keyOf), active ? keyOf(active) : selectedKey, selectedAt);
        selectedAt = now.at;
        selectedKey = now.key;
    }
    onListedChanged: settle()
    onPasswordChanged: if (password) chosen = true
    property string networkQuery: ""
    property bool strongestFirst: true
    property string copiedProfileUuid: ""
    property bool passwordVisible: false
    property string password: ""

    readonly property var networks: wifi.networks
    readonly property var profiles: wifi.profiles.filter(profile => profile.type === "802-11-wireless")
    readonly property var filteredNetworks: {
        const query = root.networkQuery.trim().toLowerCase();
        const matching = root.networks.filter(network => !query || network.name.toLowerCase().includes(query));
        return matching.slice().sort((left, right) => {
            if (left.connected !== right.connected) return left.connected ? -1 : 1;
            return root.strongestFirst ? right.signalStrength - left.signalStrength : left.name.localeCompare(right.name);
        });
    }
    readonly property var selectedNetwork: root.showingProfiles ? null : root.filteredNetworks[root.selectedIndex] ?? null
    readonly property var activeNetwork: wifi.activeNetwork
    readonly property var selectedProfile: {
        if (root.showingProfiles) return root.profiles[root.selectedIndex] ?? null;
        if (!root.selectedNetwork) return null;
        if (root.selectedNetwork.connected) return root.profiles.find(profile => profile.uuid === wifi.details[root.selectedNetwork.device.name]?.uuid) ?? null;
        const matching = root.profiles.filter(profile => profile.ssid === root.selectedNetwork.name
            && (!profile.interface || profile.interface === root.selectedNetwork.device.name));
        return matching.length === 1 ? matching[0] : null;
    }
    readonly property bool selectedIsActive: root.selectedNetwork?.connected ?? false
    readonly property bool selectedNeedsPassword: !!root.selectedNetwork && !root.selectedIsActive
        && [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(root.selectedNetwork.security)
        && (!root.selectedNetwork.known || (wifi.operationNetwork === root.selectedNetwork
            && ["password-required", "authentication-failed"].includes(wifi.operation.lastErrorCode)))
    readonly property bool selectedCanCopyPassword: !!root.selectedProfile && (!root.selectedNetwork
        || [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(root.selectedNetwork.security))
    readonly property string secretState: CortetsuSettingsNetwork.secretState
    readonly property var activeDetails: CortetsuSettingsNetwork.activeDetails

    function signalLabel(signal): string {
        const value = Number(signal ?? -1);
        if (value < 0) return qsTr("Sin medición");
        if (value >= 80) return qsTr("Excelente");
        if (value >= 60) return qsTr("Buena");
        if (value >= 35) return qsTr("Aceptable");
        return qsTr("Débil");
    }

    function signalValue(signal): real {
        return Math.max(0, Math.min(100, Number(signal ?? 0))) / 100;
    }

    function signalText(signal): string {
        const value = Number(signal ?? -1);
        return value >= 0 ? qsTr("%1 %").arg(value) : qsTr("No disponible");
    }

    function networkSignal(network): real { return network ? wifi.strengthPercent(network.signalStrength) : -1; }
    function securityLabel(network): string {
        return !network || network.security === WifiSecurityType.Open ? qsTr("Red abierta") : WifiSecurityType.toString(network.security);
    }
    function networkIsActive(network): bool {
        return !!network && (network.connected ?? (network.uuid === root.activeDetails.uuid));
    }

    function resetSelection(): void {
        chosen = false;
        selectedKey = "";
        selectedAt = 0;
        settle();
        password = "";
        passwordVisible = false;
    }

    function refreshDetails(): void {
        const device = root.activeNetwork?.device?.name ?? "";
        if (device.length > 0)
            CortetsuSettingsNetwork.refreshDetails(device);
    }

    function refreshAll(): void {
        CortetsuSettingsNetwork.refreshAll();
        Qt.callLater(root.refreshDetails);
    }

    function connectSelected(): void {
        if (!root.selectedNetwork || wifi.busy) return;
        const secret = root.selectedNeedsPassword ? root.password : "";
        root.password = "";
        root.passwordVisible = false;
        wifi.connectNetwork(root.selectedNetwork, secret, root.selectedProfile);
    }
    function retrySelected(): void {
        if (wifi.operation.kind === "connect" && wifi.operationNetwork === root.selectedNetwork && root.selectedNetwork) root.connectSelected();
        else root.refreshAll();
    }
    function copySelectedPassword(): void {
        if (root.selectedProfile) { root.copiedProfileUuid = root.selectedProfile.uuid; CortetsuSettingsNetwork.copyPassword(root.selectedProfile.uuid); }
    }
    function disconnectSelected(): void {
        if (root.selectedIsActive) wifi.disconnectNetwork(root.selectedNetwork);
    }
    function forgetSelected(): void {
        if (root.selectedProfile) wifi.forgetProfile(root.selectedProfile.uuid);
    }
    function disconnectProfile(): void {
        const network = root.networks.find(item => item.connected && wifi.details[item.device.name]?.uuid === root.selectedProfile?.uuid);
        if (network) wifi.disconnectNetwork(network);
    }
    function detailsValue(value): string {
        return String(value ?? "").length > 0 ? String(value) : qsTr("No disponible");
    }

    onShowingProfilesChanged: resetSelection()
    onNetworkQueryChanged: resetSelection()

    onSelectedNetworkChanged: { root.password = ""; root.passwordVisible = false; CortetsuSettingsNetwork.cancelPasswordCopy(); }
    onSelectedProfileChanged: if (copiedProfileUuid && selectedProfile?.uuid !== copiedProfileUuid) { copiedProfileUuid = ""; CortetsuSettingsNetwork.cancelPasswordCopy(); }
    onVisibleChanged: {
        wifi.setScanOwner(scanOwner, visible);
        if (!visible) { root.password = ""; root.passwordVisible = false; CortetsuSettingsNetwork.cancelPasswordCopy(); }
    }
    Component.onCompleted: { wifi.setScanOwner(scanOwner, visible); Qt.callLater(root.refreshDetails); }
    Component.onDestruction: { wifi.setScanOwner(scanOwner, false); CortetsuSettingsNetwork.cancelPasswordCopy(); }

    Connections {
        target: CortetsuSettingsNetwork

        function onNetworksChanged(): void {
            root.refreshDetails();
        }

        function onActiveSsidChanged(): void {
            root.refreshDetails();
        }

        function onActiveDeviceChanged(): void {
            root.refreshDetails();
        }
    }

    readonly property var operation: CortetsuSettingsNetwork.operation
    readonly property bool radioBusy: CortetsuSettingsNetwork.busy && operation.kind === "enable"

    SettingsGroup {
        id: radio

        SettingToggleRow {
            objectName: "wifiPower"
            title: qsTr("Wi-Fi")
            detail: !root.wifi.hardwareEnabled
                ? qsTr("Apagado por el interruptor del equipo")
                : CortetsuSettingsNetwork.wifiEnabled ? qsTr("Encendido") : qsTr("Apagado")
            checked: CortetsuSettingsNetwork.wifiEnabled
            disabled: !root.wifi.hardwareEnabled
            status: root.radioBusy
                ? "busy"
                : root.operation.kind === "enable" && CortetsuSettingsNetwork.state === "error" ? "error" : ""
            statusText: root.radioBusy ? qsTr("Aplicando…") : CortetsuSettingsNetwork.error
            onToggled: value => CortetsuSettingsNetwork.setWifi(value)
        }
    }

    CortetsuSurface {
        Layout.fillWidth: true
        visible: CortetsuSettingsNetwork.state === "error" && root.operation.kind !== "enable"
        implicitHeight: errorRow.implicitHeight + CortetsuDesign.spacingStandard * 2
        baseColor: Qt.alpha(CortetsuDesign.colorWarning, 0.12)
        outlineColor: Qt.alpha(CortetsuDesign.colorWarning, 0.54)
        outlined: true
        radiusValue: CortetsuDesign.radiusMedium

        RowLayout {
            id: errorRow
            anchors.fill: parent
            anchors.margins: CortetsuDesign.spacingStandard
            spacing: CortetsuDesign.spacingStandard

            CortetsuIcon {
                text: "warning"
                color: CortetsuDesign.colorWarning
                iconSize: CortetsuTypography.iconMediumPx
            }

            CortetsuText {
                Layout.fillWidth: true
                text: CortetsuSettingsNetwork.error
                textSize: CortetsuTypography.bodySmallPx
                color: CortetsuDesign.colorWarning
                // The reason is what lets someone act on it: wrap, never cut.
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
            }

            CortetsuButton {
                compact: true
                icon: "refresh"
                label: qsTr("Reintentar")
                disabled: CortetsuSettingsNetwork.busy
                onClicked: root.retrySelected()
            }
        }
    }

    SettingsColumns {
        objectName: "networkColumns"
        split: true

        NetworkHero {
            page: root
        }

        NetworkListPanel {
            page: root
        }

        aside: NetworkDetailPanel {
            page: root
        }
    }
}
