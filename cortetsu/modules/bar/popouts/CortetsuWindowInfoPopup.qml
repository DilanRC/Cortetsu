pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../CortetsuToplevels.js" as Toplevels
import "../../WindowPrivacy.js" as WindowPrivacy
import ".."
import "../.."

CortetsuSurface {
    id: root

    required property var screen
    required property var client
    required property var popouts

    focus: visible
    Keys.onEscapePressed: event => {
        event.accepted = true;
        root.popouts.close();
    }

    implicitWidth: 720
    implicitHeight: 360
    radiusValue: CortetsuDesign.radiusLarge
    baseColor: CortetsuDesign.colorSurfaceGlassStrong
    outlined: true

    RowLayout {
        id: body
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingComfortable
        z: 1

        Rectangle {
            Layout.preferredWidth: 300
            Layout.preferredHeight: 300
            Layout.fillHeight: true
            color: CortetsuDesign.colorSurfaceGlass
            radius: CortetsuDesign.radiusMedium

            Column {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingStandard
                spacing: CortetsuDesign.spacingCompact

                CortetsuText {
                    width: parent.width
                    text: root.client ? WindowPrivacy.title(root.client.lastIpcObject?.class, root.client.title, CortetsuConfig.privateApps, qsTr("Ventana privada")) : qsTr("No hay ventana activa")
                    textSize: CortetsuTypography.titleMediumPx
                    wrapMode: Text.WordWrap
                }
                CortetsuText {
                    width: parent.width
                    text: root.client?.lastIpcObject.class ?? qsTr("Escritorio")
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }

                CortetsuDivider {
                    width: parent.width
                }

                Detail { icon: "location_on"; text: qsTr("Dirección: 0x%1").arg(root.client?.address ?? "desconocida") }
                Detail { icon: "workspaces"; text: qsTr("Espacio: %1").arg(root.client?.workspace?.name ?? "desconocido") }
                Detail { icon: "desktop_windows"; text: qsTr("Monitor: %1").arg(root.client?.monitor?.name ?? "desconocido") }
                Detail {
                    readonly property var size: Toplevels.sizeOf(root.client?.lastIpcObject)
                    icon: "resize"
                    text: size ? qsTr("Tamaño: %1 × %2").arg(size.width).arg(size.height) : qsTr("Tamaño: desconocido")
                }
                Detail {
                    readonly property string protocol: Toplevels.protocolOf(root.client?.lastIpcObject)
                    icon: "layers"
                    text: protocol === "xwayland" ? qsTr("Protocolo: XWayland")
                        : protocol === "wayland" ? qsTr("Protocolo: Wayland nativo")
                        : qsTr("Protocolo: desconocido")
                }
            }
        }

        ColumnLayout {
            Layout.preferredHeight: 300
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: CortetsuDesign.spacingStandard

            CortetsuText {
                text: qsTr("Controles de ventana")
                textSize: CortetsuTypography.titleSmallPx
            }

            Flow {
                Layout.fillWidth: true
                spacing: CortetsuDesign.spacingCompact

                CortetsuButton {
                    compact: true
                    disabled: !root.client
                    label: root.client?.lastIpcObject.floating ? qsTr("Mosaico") : qsTr("Flotante")
                    icon: root.client?.lastIpcObject.floating ? "grid_view" : "picture_in_picture"
                    onClicked: root.dispatchWindow("float")
                }
                CortetsuButton {
                    compact: true
                    disabled: !root.client
                    label: root.client?.lastIpcObject.pinned ? qsTr("Desfijar") : qsTr("Fijar")
                    icon: "keep"
                    onClicked: root.dispatchWindow("pin")
                }
                CortetsuButton {
                    compact: true
                    disabled: !root.client
                    label: qsTr("Cerrar")
                    icon: "close"
                    danger: true
                    onClicked: root.dispatchWindow("kill")
                }
            }

            CortetsuText {
                text: qsTr("Mover al espacio de trabajo")
                textSize: CortetsuTypography.titleSmallPx
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 5
                rowSpacing: CortetsuDesign.spacingCompact
                columnSpacing: CortetsuDesign.spacingCompact

                Repeater {
                    model: 10
                    CortetsuButton {
                        required property int index
                        compact: true
                        label: String(index + 1)
                        active: root.client?.workspace?.id === index + 1
                        disabled: !root.client || active
                        onClicked: root.moveToWorkspace(index + 1)
                    }
                }
            }

            Item { Layout.fillHeight: true }

            CortetsuButton {
                Layout.alignment: Qt.AlignRight
                compact: true
                icon: "close"
                label: qsTr("Listo")
                onClicked: root.popouts.close()
            }
        }
    }

    function windowAddress(): string {
        return root.client?.lastIpcObject?.address ?? root.client?.address ?? "";
    }

    function dispatchWindow(action: string): void {
        if (!root.client)
            return;
        const address = root.windowAddress();
        if (action === "float")
            CortetsuHypr.toggleFloat(address);
        else if (action === "pin")
            CortetsuHypr.togglePin(address);
        else if (action === "kill")
            CortetsuHypr.killWindow(address);
    }

    function moveToWorkspace(workspace: int): void {
        if (!root.client)
            return;
        CortetsuHypr.moveWindow(root.windowAddress(), workspace, true);
    }

    component Detail: RowLayout {
        required property string icon
        required property string text
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingCompact
        CortetsuIcon { text: parent.icon; color: CortetsuDesign.colorIndicator }
        CortetsuText { Layout.fillWidth: true; text: parent.text; elide: Text.ElideRight; textSize: CortetsuDesign.bodySmallPx }
    }
}
