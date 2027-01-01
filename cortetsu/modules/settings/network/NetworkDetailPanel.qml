pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../services"
import "../.."
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../controls"
import "../../desktop" as Desktop

// What can be read and done about the selection: the link's addresses and
// its actions when connected, the way in when it is not, and the stored
// preferences of a saved profile. Forgetting always asks twice.
ColumnLayout {
    id: root

    required property var page
    readonly property bool onNetwork: !root.page.showingProfiles && !!root.page.selectedNetwork
    readonly property bool onProfile: root.page.showingProfiles && !!root.page.selectedProfile
    // The physical ones, the unknown, and up to four virtual ones that have carried
    // something: a computer with containers has dozens that do not.
    readonly property var trafficRows: NetworkUsage.counted.concat(NetworkUsage.pending.slice(0, 8),
        NetworkUsage.apart.filter(name => NetworkUsage.interfaces[name].rx + NetworkUsage.interfaces[name].tx > 0).slice(0, 4))
    readonly property bool connecting: root.page.wifi.operationNetwork === root.page.selectedNetwork
        && root.page.wifi.operation.state === "connecting"

    Layout.fillWidth: true
    spacing: CortetsuDesign.spacingSection

    // What the link reports, to scan. What can be done about it is apart.
    SettingsGroup {
        objectName: "connectionState"
        layoutMode: "boxed"
        visible: root.onNetwork && root.page.selectedIsActive
        title: qsTr("Estado de la conexión")

        SettingValueRow {
            objectName: "networkAddress"
            title: qsTr("IPv4")
            value: root.page.detailsValue(root.page.activeDetails.address)
        }

        SettingValueRow {
            title: qsTr("Puerta de enlace")
            value: root.page.detailsValue(root.page.activeDetails.gateway)
        }

        SettingValueRow {
            title: qsTr("DNS")
            value: root.page.detailsValue((root.page.activeDetails.dns ?? []).join(", "))
        }

        SettingValueRow {
            objectName: "networkSignalFact"
            title: qsTr("Señal")
            value: root.page.signalText(root.page.networkSignal(root.page.selectedNetwork))
        }

        SettingValueRow {
            visible: CortetsuSettingsNetwork.detailsState === "error"
            title: qsTr("No se pudieron leer los detalles")
            detail: CortetsuSettingsNetwork.detailsError
            attention: true
        }
    }

    SettingsGroup {
        objectName: "connectionActions"
        layoutMode: "boxed"
        visible: root.onNetwork && root.page.selectedIsActive
        title: qsTr("Acciones")

        SettingToggleRow {
            objectName: "networkAutoconnect"
            visible: !!root.page.selectedProfile
            title: qsTr("Conexión automática")
            detail: qsTr("Conectar cuando la red esté al alcance")
            checked: root.page.selectedProfile?.autoconnect ?? false
            disabled: CortetsuSettingsNetwork.busy
            onToggled: checked => root.page.wifi.setAutoconnect(root.page.selectedProfile.uuid, checked)
        }

        SettingActionRow {
            objectName: "disconnectNetwork"
            title: qsTr("Desconectar")
            detail: qsTr("Conserva el perfil guardado")
            actionLabel: qsTr("Desconectar")
            disabled: CortetsuSettingsNetwork.busy
            onActivated: root.page.disconnectSelected()
        }

        SettingActionRow {
            objectName: "forgetNetwork"
            visible: !!root.page.selectedProfile
            title: qsTr("Olvidar esta red")
            detail: armed
                ? qsTr("Se borrará el perfil y su contraseña. Pulsa de nuevo para confirmar.")
                : qsTr("Borra el perfil y su contraseña")
            actionLabel: qsTr("Olvidar")
            danger: true
            confirm: true
            disabled: CortetsuSettingsNetwork.busy
            onActivated: root.page.forgetSelected()
        }
    }

    SettingsGroup {
        objectName: "connectionJoin"
        visible: root.onNetwork && !root.page.selectedIsActive
        title: qsTr("Conectar")
        icon: "wifi"
        detail: root.page.selectedNeedsPassword
            ? qsTr("Esta red pide contraseña.")
            : root.page.selectedNetwork?.known
                ? qsTr("Ya tienes un perfil guardado para esta red.")
                : qsTr("Red abierta: no se pide contraseña y el tráfico no va cifrado.")

        SettingRow {
            visible: root.page.selectedNeedsPassword
            title: qsTr("Contraseña")

            TextField {
                id: passwordField
                objectName: "entry"
                implicitWidth: Math.min(240, root.width * 0.5)
                implicitHeight: CortetsuDesign.controlHeight
                echoMode: root.page.passwordVisible ? TextInput.Normal : TextInput.Password
                text: root.page.password
                onTextEdited: root.page.password = text
                onAccepted: if (text.length > 0) root.page.connectSelected()
                color: CortetsuDesign.colorOnSurface
                placeholderText: qsTr("Contraseña de Wi-Fi")
                placeholderTextColor: CortetsuDesign.colorOnSurfaceVariant
                selectionColor: CortetsuDesign.colorPrimaryContainer
                selectedTextColor: CortetsuDesign.colorOnPrimaryContainer
                font.family: CortetsuDesign.fontUi
                Accessible.name: qsTr("Contraseña de Wi-Fi")
                Accessible.passwordEdit: true
                background: Rectangle {
                    color: CortetsuDesign.colorSurfaceHigh
                    radius: CortetsuDesign.radiusSmall
                    border.width: passwordField.activeFocus ? 2 : 1
                    border.color: passwordField.activeFocus ? CortetsuDesign.colorIndicator : CortetsuDesign.colorOutlineVariant
                }
            }

            CortetsuButton {
                compact: true
                label: ""
                icon: root.page.passwordVisible ? "visibility_off" : "visibility"
                tooltipText: root.page.passwordVisible ? qsTr("Ocultar contraseña") : qsTr("Mostrar contraseña")
                Accessible.name: tooltipText
                onClicked: root.page.passwordVisible = !root.page.passwordVisible
            }
        }

        SettingActionRow {
            objectName: "connectNetwork"
            title: root.page.selectedNetwork?.name || qsTr("Red sin nombre")
            detail: root.page.securityLabel(root.page.selectedNetwork)
            status: root.connecting ? "busy" : ""
            statusText: qsTr("Conectando…")
            actionLabel: qsTr("Conectar")
            actionIcon: "wifi"
            actionDisabled: CortetsuSettingsNetwork.busy
                || (root.page.selectedNeedsPassword && root.page.password.length === 0)
            onActivated: root.page.connectSelected()
        }
    }

    SettingsGroup {
        objectName: "savedProfile"
        layoutMode: "boxed"
        visible: root.onProfile
        title: root.page.selectedProfile?.name ?? ""
        icon: "bookmark"
        detail: qsTr("Perfil guardado en NetworkManager")

        SettingToggleRow {
            title: qsTr("Conexión automática")
            detail: qsTr("Conectar cuando la red esté al alcance")
            checked: root.page.selectedProfile?.autoconnect ?? false
            disabled: CortetsuSettingsNetwork.busy
            onToggled: checked => root.page.wifi.setAutoconnect(root.page.selectedProfile?.uuid ?? "", checked)
        }

        SettingActionRow {
            visible: root.page.selectedProfile?.uuid === root.page.activeDetails.uuid
            title: qsTr("Desconectar")
            detail: qsTr("Es la red en uso; el perfil se conserva")
            actionLabel: qsTr("Desconectar")
            disabled: CortetsuSettingsNetwork.busy
            onActivated: root.page.disconnectProfile()
        }

        SettingActionRow {
            objectName: "forgetProfile"
            title: qsTr("Olvidar perfil")
            detail: armed
                ? qsTr("Se borrará el perfil y su contraseña. Pulsa de nuevo para confirmar.")
                : qsTr("Borra el perfil y su contraseña")
            actionLabel: qsTr("Olvidar")
            danger: true
            confirm: true
            disabled: CortetsuSettingsNetwork.busy
            onActivated: root.page.wifi.forgetProfile(root.page.selectedProfile?.uuid ?? "")
        }
    }

    // design-lint: allow state-dead-end: nothing chosen yet, the list beside it is the action
    CortetsuStateMessage {
        objectName: "networkDetailState"
        Layout.fillWidth: true
        Layout.topMargin: CortetsuDesign.spacingSpacious
        visible: !root.onNetwork && !root.onProfile
        kind: "empty"
        icon: root.page.showingProfiles ? "bookmark" : "wifi_find"
        title: root.page.showingProfiles ? qsTr("Selecciona un perfil") : qsTr("Selecciona una red")
        detail: root.page.showingProfiles
            ? qsTr("Elige un perfil para administrar su conexión automática")
            : qsTr("Elige una red de la lista para ver su estado y sus acciones")
    }

    CortetsuText {
        objectName: "networkLastMessage"
        Layout.fillWidth: true
        visible: CortetsuSettingsNetwork.lastMessage.length > 0
        text: CortetsuSettingsNetwork.lastMessage
        textSize: CortetsuTypography.bodySmallPx
        color: CortetsuDesign.colorSuccess
        wrapMode: Text.WordWrap
    }

    // 01-settings: how much went through, from the kernel's counters (all
    // interfaces since boot) and the last minute of downloads. Sampled only
    // while this page shows.
    SettingsGroup {
        objectName: "networkUsage"
        layoutMode: "boxed"
        title: qsTr("Uso de la red")
        detail: NetworkUsage.counted.length === 0 ? qsTr("Desde que se encendió el equipo")
            : qsTr("Desde que se encendió el equipo, por %1").arg(NetworkUsage.counted.join(", "))

        CortetsuText {
            objectName: "networkUsageNote"
            Layout.fillWidth: true
            Layout.leftMargin: CortetsuDesign.spacingStandard
            Layout.rightMargin: CortetsuDesign.spacingStandard
            visible: text.length > 0
            wrapMode: Text.WordWrap
            textSize: CortetsuTypography.labelSmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            text: NetworkUsage.stale ? qsTr("La última lectura falló. Estos valores son de las %1.").arg(Qt.formatTime(new Date(NetworkUsage.readAt), "HH:mm:ss"))
                : NetworkUsage.attribution === "partial" ? NetworkUsage.old.length > 0 ? qsTr("La última lectura llegó cortada. Lo de %1 es anterior y no hay total hasta la siguiente.").arg(NetworkUsage.old.join(", ")) : qsTr("La última lectura llegó cortada: no hay total hasta la siguiente.")
                : NetworkUsage.attribution === "incomplete" ? qsTr("Atribución incompleta: no se sabe qué es %1 y podría contar dos veces, así que no hay total.").arg(NetworkUsage.pending.join(", "))
                : NetworkUsage.apart.some(name => NetworkUsage.interfaces[name].rx + NetworkUsage.interfaces[name].tx > 0)
                    ? qsTr("Las VPN y las redes virtuales no se suman: su tráfico ya pasa por estas interfaces.") : ""
        }

        Desktop.ServiceUse { target: NetworkUsage; active: root.visible }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: CortetsuDesign.spacingStandard
            Layout.rightMargin: CortetsuDesign.spacingStandard
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: CortetsuDesign.spacingSection
            Repeater {
                model: [[qsTr("Descarga"), "arrow_downward", NetworkUsage.downloadTotal], [qsTr("Subida"), "arrow_upward", NetworkUsage.uploadTotal]]
                delegate: RowLayout {
                    required property var modelData
                    spacing: CortetsuDesign.spacingCompact
                    CortetsuIcon { text: parent.modelData[1]; iconSize: CortetsuTypography.iconMediumPx; color: CortetsuDesign.colorPrimary }
                    ColumnLayout {
                        spacing: 0
                        CortetsuText {
                            text: { const b = parent.parent.modelData[2]; if (b === null) return NetworkUsage.attribution === "none" ? qsTr("Leyendo…") : qsTr("Sin total"); return b >= 1073741824 ? qsTr("%1 GB").arg((b / 1073741824).toFixed(1)) : qsTr("%1 MB").arg(Math.round(b / 1048576)); }
                            textSize: CortetsuTypography.titleSmallPx
                            font.weight: Font.DemiBold
                        }
                        CortetsuText { text: parent.parent.modelData[0]; textSize: CortetsuTypography.labelSmallPx; color: CortetsuDesign.colorOnSurfaceVariant }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            // The last minute of download speed, one bar per sample.
            Row {
                Layout.alignment: Qt.AlignBottom
                spacing: 3
                readonly property real peak: Math.max(1, ...NetworkUsage.downloadHistory)
                Repeater {
                    model: NetworkUsage.downloadHistory.slice(-16)
                    delegate: Rectangle {
                        required property var modelData
                        anchors.bottom: parent.bottom
                        width: 5
                        // No reading leaves its place empty; zero is a dot.
                        opacity: modelData === null ? 0 : 1
                        height: Math.max(3, 36 * modelData / parent.peak)
                        radius: width / 2
                        color: CortetsuDesign.colorPrimary
                    }
                }
            }
        }

        // Each one by itself: what the total is made of, and what it is not.
        Repeater {
            // By name, so a reading does not make the rows again.
            model: ScriptModel { values: root.trafficRows }
            delegate: SettingValueRow {
                required property string modelData
                readonly property var item: NetworkUsage.interfaces[modelData] ?? null
                objectName: `traffic-${modelData}`
                title: modelData
                detail: NetworkUsage.old.includes(modelData) ? qsTr("Lectura anterior: la última no la nombra")
                    : NetworkUsage.counted.includes(modelData) ? qsTr("Física: cuenta en el total")
                    : NetworkUsage.apart.includes(modelData) ? qsTr("Virtual: pasa por otra, no se suma") : qsTr("Sin identificar: no se suma")
                value: item ? qsTr("↓ %1 · ↑ %2").arg(NetworkUsage.rateText(item.rxRate)).arg(NetworkUsage.rateText(item.txRate)) : ""
            }
        }
        SettingActionRow {
            objectName: "trafficReclassify"
            visible: NetworkUsage.attribution === "incomplete"
            title: qsTr("Volver a identificar las interfaces")
            detail: qsTr("Pregunta otra vez al sistema qué es cada una")
            actionLabel: qsTr("Reintentar")
            onActivated: NetworkUsage.reclassify()
        }
    }
}
