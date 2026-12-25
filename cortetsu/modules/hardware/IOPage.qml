pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "summary"
import "Format.js" as Format
import "../../services"
import Quickshell

// Storage and network: how full the root disk is, what each device is moving
// now, and the link this machine is on.
Item {
    id: root

    required property var snapshot

    readonly property var disk: snapshot?.disk ?? ({})
    readonly property var diskIo: snapshot?.disk_io ?? ({})
    readonly property var network: snapshot?.network ?? ({})
    readonly property var disks: snapshot?.disks_io ?? []
    readonly property bool online: !!network?.interface

    // Open this PID in the Procesos page (the owner of a listening port).
    signal processRequested(int pid, real startTicks)

    function rate(value, unit): string {
        return Format.withUnit(value, 1, unit);
    }

    PortsProbe {
        id: portsProbe
        // Reads only while this page is on screen.
        active: root.visible
    }

    // F5 H-1/H-3: a window too short for both columns scrolls instead of
    // letting a panel draw past the page. The two lists keep at least this
    // much height (header, a few rows, the buttons) and the page makes room.
    readonly property real minListPanel: 220
    // Below this page height the network card keeps only its essentials, so
    // the two lists under it still get their minimum (the full card is 336 px).
    readonly property bool compactLink: root.height < 760
    // Space under the network card for Puertos and Volúmenes, and how it is
    // shared: each list takes its natural height when both fit; otherwise one
    // that needs less than half keeps its natural height and the other takes
    // the rest; otherwise the space splits in proportion to what each needs.
    // Neither goes below the minimum (the page then scrolls); a list with
    // little to show (empty, loading) leaves its place to the other.
    readonly property real listSpace: root.height - linkPanel.height - side.spacing * 2
    readonly property real portsNeed: portsPanel.naturalHeight
    readonly property real volumesNeed: volumesPanel.naturalHeight
    function share(need, other): real {
        const space = root.listSpace;
        let result;
        if (need + other <= space)
            result = need;
        else if (other <= space / 2)
            result = space - Math.max(other, root.minListPanel);
        else if (need <= space / 2)
            result = need;
        else
            result = space * need / (need + other);
        // Each list keeps its minimum and leaves the other its own.
        return Math.min(Math.max(root.minListPanel, result), Math.max(root.minListPanel, space - root.minListPanel));
    }
    readonly property real portsShare: share(portsNeed, volumesNeed)
    readonly property real volumesShare: share(volumesNeed, portsNeed)

    // Brings a panel into view when its list takes the keyboard focus.
    function reveal(panel): void {
        const top = panel.mapToItem(scroller.contentItem, 0, 0).y;
        const bottom = top + panel.height;
        if (top < scroller.contentY)
            scroller.contentY = Math.max(0, top);
        else if (bottom > scroller.contentY + scroller.height)
            scroller.contentY = Math.min(scroller.contentHeight - scroller.height, bottom - scroller.height);
    }

    Flickable {
        id: scroller
        objectName: "ioScroller"
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, storage.height, side.height)
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Row {
            width: scroller.width
            spacing: CortetsuDesign.spacingStandard

            Column {
                id: storage
                width: Math.round((parent.width - parent.spacing) * 0.56)
                spacing: CortetsuDesign.spacingStandard

                Panel {
                    id: diskPanel
                    width: parent.width
                    height: rootDisk.implicitHeight + padding * 2

                    Column {
                        id: rootDisk
                        width: parent.width
                        spacing: CortetsuDesign.spacingUnit

                        SummaryLabel {
                            icon: "hard_drive"
                            text: qsTr("Disco raíz")
                            detail: Format.join([root.diskIo?.device ?? "", root.diskIo?.model ?? ""])
                        }

                        Item {
                            width: parent.width
                            height: 40

                            CortetsuText {
                                id: usage
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                text: Format.percent(root.disk?.usage) || qsTr("Sin lectura")
                                textSize: CortetsuTypography.displaySmallPx
                                font.weight: Font.DemiBold
                            }

                            CortetsuText {
                                anchors.left: usage.right
                                anchors.leftMargin: CortetsuDesign.spacingStandard
                                anchors.baseline: usage.baseline
                                text: Format.ratioGib(root.disk?.used_gb, root.disk?.total_gb, 0)
                                color: CortetsuDesign.colorOnSurfaceMuted
                                textSize: CortetsuTypography.bodyLargePx
                            }
                        }

                        CortetsuProgressBar {
                            width: parent.width
                            value: Format.fraction(root.disk?.usage)
                            barHeight: 6
                        }

                        Item { width: 1; height: CortetsuDesign.spacingCompact }

                        Grid {
                            width: parent.width
                            columns: 2
                            columnSpacing: CortetsuDesign.spacingSpacious

                            readonly property real cell: (width - columnSpacing) / 2

                            FactRow { width: parent.cell; label: qsTr("Libre"); value: Format.gib(root.disk?.free_gb, 0); emphasized: true }
                            FactRow { width: parent.cell; label: qsTr("En uso"); value: Format.gib(root.disk?.used_gb, 0) }
                            FactRow { width: parent.cell; label: qsTr("Lectura"); value: root.rate(root.diskIo?.read_mib_s, "MiB/s") }
                            FactRow { width: parent.cell; label: qsTr("Escritura"); value: root.rate(root.diskIo?.write_mib_s, "MiB/s") }
                            FactRow { width: parent.cell; label: qsTr("Lecturas por segundo"); value: Format.fixed(root.diskIo?.read_iops, 0) }
                            FactRow { width: parent.cell; label: qsTr("Escrituras por segundo"); value: Format.fixed(root.diskIo?.write_iops, 0) }
                            FactRow { width: parent.cell; label: qsTr("Leído desde el arranque"); value: Format.withUnit(root.diskIo?.read_total_gb, 1, "GB") }
                            FactRow { width: parent.cell; label: qsTr("Escrito desde el arranque"); value: Format.withUnit(root.diskIo?.write_total_gb, 1, "GB") }
                        }
                    }
                }

                Panel {
                    id: devicesPanel
                    width: parent.width
                    height: devices.implicitHeight + padding * 2

                    Column {
                        id: devices
                        width: parent.width
                        spacing: CortetsuDesign.spacingUnit

                        SummaryLabel {
                            icon: "storage"
                            text: qsTr("Dispositivos")
                            detail: root.disks.length > 0 ? qsTr("%1 detectados").arg(root.disks.length) : ""
                        }

                        Item { width: 1; height: CortetsuDesign.spacingUnit }

                        CortetsuText {
                            visible: root.disks.length === 0
                            text: qsTr("No se detectó ningún dispositivo de bloque")
                            color: CortetsuDesign.colorOnSurfaceVariant
                            textSize: CortetsuTypography.bodySmallPx
                        }

                        Repeater {
                            model: root.disks.length

                            delegate: Item {
                                id: device
                                required property int index
                                readonly property var entry: root.disks[device.index] ?? ({})

                                width: devices.width
                                height: CortetsuDesign.tabHeight

                                CortetsuText {
                                    id: deviceName
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 84
                                    text: device.entry.device ?? ""
                                    textSize: CortetsuTypography.bodyPx
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                CortetsuText {
                                    anchors.left: deviceName.right
                                    anchors.right: deviceRates.left
                                    anchors.rightMargin: CortetsuDesign.spacingStandard
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Format.join([
                                        device.entry.model ?? "",
                                        device.entry.rotational ? qsTr("disco giratorio") : ""
                                    ])
                                    color: CortetsuDesign.colorOnSurfaceVariant
                                    textSize: CortetsuTypography.bodySmallPx
                                    elide: Text.ElideRight
                                }

                                CortetsuText {
                                    id: deviceRates
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("lee %1 · escribe %2 MiB/s")
                                        .arg(Format.fixed(device.entry.read_mib_s, 1) || "0.0")
                                        .arg(Format.fixed(device.entry.write_mib_s, 1) || "0.0")
                                    color: CortetsuDesign.colorOnSurfaceMuted
                                    textSize: CortetsuTypography.bodySmallPx
                                }
                            }
                        }
                    }
                }
            }

            Column {
                id: side
                width: parent.width - storage.width - parent.spacing
                spacing: CortetsuDesign.spacingStandard

                Panel {
                    id: linkPanel
                    width: parent.width
                    height: link.implicitHeight + padding * 2

                    Column {
                        id: link
                        width: parent.width
                        spacing: CortetsuDesign.spacingUnit

                        SummaryLabel {
                            icon: root.online ? "lan" : "signal_disconnected"
                            text: qsTr("Red")
                            detail: root.compactLink && root.online ? (root.network.ssid || root.network.interface) : (root.network?.interface ?? "")
                        }

                        Item {
                            visible: !root.compactLink
                            width: parent.width
                            height: 40

                            CortetsuText {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                text: root.online ? (root.network.ssid || root.network.interface) : qsTr("Sin conexión")
                                textSize: CortetsuTypography.titleLargePx
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }

                        Item { visible: !root.compactLink; width: 1; height: CortetsuDesign.spacingCompact }

                        CortetsuText {
                            visible: !root.online
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: qsTr("Ninguna interfaz tiene ruta de salida. Las conexiones se gestionan desde el indicador de red de la barra.")
                            color: CortetsuDesign.colorOnSurfaceVariant
                            textSize: CortetsuTypography.bodySmallPx
                        }

                        Column {
                            visible: root.online
                            width: parent.width

                            FactRow { width: parent.width; label: qsTr("Bajada"); value: root.rate(root.network?.rx_mbps, "Mb/s"); emphasized: true }
                            FactRow { width: parent.width; label: qsTr("Subida"); value: root.rate(root.network?.tx_mbps, "Mb/s"); emphasized: true }
                            FactRow { visible: !root.compactLink; width: parent.width; label: qsTr("Recibido desde el arranque"); value: Format.withUnit(root.network?.rx_total_gb, 2, "GB") }
                            FactRow { visible: !root.compactLink; width: parent.width; label: qsTr("Enviado desde el arranque"); value: Format.withUnit(root.network?.tx_total_gb, 2, "GB") }
                            FactRow { visible: !!root.network?.ssid; width: parent.width; label: qsTr("Señal"); value: Format.withUnit(root.network?.signal_dbm, 0, "dBm") }
                            FactRow { visible: !root.compactLink && !!root.network?.ssid; width: parent.width; label: qsTr("Velocidad de enlace"); value: Format.withUnit(root.network?.bitrate_mbps, 0, "Mb/s") }
                            FactRow { width: parent.width; label: qsTr("IPv4"); value: root.network?.ipv4 ?? "" }
                            FactRow { visible: !root.compactLink; width: parent.width; label: qsTr("MAC"); value: root.network?.mac ?? "" }
                        }
                    }
                }

                // F5 H-3: what listens on the network; it takes what the link leaves.
                PortsPanel {
                    id: portsPanel
                    objectName: "portsPanel"
                    width: parent.width
                    availableHeight: root.portsShare
                    onRevealRequested: root.reveal(portsPanel)
                    loadState: portsProbe.loadState
                    errorText: portsProbe.error
                    ports: portsProbe.ports
                    stale: portsProbe.stale
                    truncated: portsProbe.truncated
                    onRefreshRequested: portsProbe.refresh()
                    onCopyRequested: text => Quickshell.clipboardText = text
                    onProcessRequested: (pid, startTicks) => root.processRequested(pid, startTicks)
                    stopping: portsProbe.stopping
                    notice: portsProbe.notice
                    onOpenRequested: address => CortetsuProcessLauncher.openUri(address)
                    onStopRequested: container => portsProbe.stopContainer(container)
                }

                // F5 H-1: sticks and cards share the space under the network card.
                VolumesPanel {
                    id: volumesPanel
                    objectName: "volumesPanel"
                    width: parent.width
                    availableHeight: root.volumesShare
                    onRevealRequested: root.reveal(volumesPanel)
                }
            }
        }
    }
}
