pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "summary"
import "Ports.js" as Ports

// F5 H-3: what listens on this machine. A view only: the probe lists, the
// page decides what copying and opening a process mean (see IOPage). Nothing
// here stops a process; Procesos has the signals, with the identity check.
// Up/Down (or J/K) choose, C copies "address:port", Enter opens the owner in
// Procesos when it is one of your own processes, A refreshes.
Panel {
    id: root

    // The height the page leaves for this panel; the list scrolls inside it.
    property real availableHeight: 360

    // "loading" before the first answer, then "ready" or "error".
    property string loadState: "loading"
    property string errorText: ""
    property var ports: []
    // The last refresh failed but an older list is still shown.
    property bool stale: false
    property bool truncated: false
    property string selectedKey: ""
    // The row whose address was just copied, for the check mark.
    property string copiedKey: ""

    readonly property int selectedIndex: Ports.indexOf(ports, selectedKey)
    readonly property var selected: selectedIndex >= 0 ? ports[selectedIndex] : null
    readonly property bool canJump: Ports.canJump(selected)

    signal refreshRequested()
    signal copyRequested(string text)
    // The start time (clock ticks, -1 when unknown) with the PID names one process.
    signal processRequested(int pid, real startTicks)

    height: Math.min(availableHeight, body.implicitHeight + padding * 2)
    // What the panel draws never leaves it: the list takes the budget below.
    clip: true
    signal revealRequested()

    // Height of everything in the panel but the list: label, messages, buttons and the gaps.
    // What the panel would take with room to spare: its chrome plus every row.
    readonly property real naturalHeight: padding * 2 + chrome + (list.visible ? list.contentHeight : -body.spacing)
    readonly property real chrome: {
        let total = 0;
        let count = 0;
        for (const child of body.children) {
            if (child === list || !child.visible)
                continue;
            total += child.height;
            count += 1;
        }
        return total + body.spacing * count;
    }

    onPortsChanged: {
        // The choice follows the endpoint, not the row: it survives a
        // refresh and falls to the first row only when its own socket left.
        if (Ports.indexOf(ports, selectedKey) < 0)
            selectedKey = ports.length > 0 ? Ports.key(ports[0]) : "";
        if (Ports.indexOf(ports, copiedKey) < 0)
            copiedKey = "";
    }

    function move(delta): void {
        if (ports.length === 0)
            return;
        const at = Math.max(0, Math.min(ports.length - 1, (selectedIndex < 0 ? 0 : selectedIndex) + delta));
        selectedKey = Ports.key(ports[at]);
        list.positionViewAtIndex(at, ListView.Contain);
    }

    function copy(): void {
        if (!selected)
            return;
        root.copiedKey = Ports.key(selected);
        copiedReset.restart();
        root.copyRequested(Ports.copyText(selected));
    }

    function jump(): void {
        if (root.canJump)
            root.processRequested(Number(selected.pid), Number(selected.start_ticks ?? -1));
    }

    Timer {
        id: copiedReset
        interval: 2000
        onTriggered: root.copiedKey = ""
    }

    Column {
        id: body
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        SummaryLabel {
            icon: "lan"
            text: qsTr("Puertos en escucha")
            detail: root.loadState === "ready" ? Ports.summary(root.ports) : ""
        }

        CortetsuStateMessage {
            objectName: "portsState"
            width: parent.width
            visible: root.loadState !== "ready" || root.ports.length === 0
            kind: root.loadState === "loading" ? "loading" : root.loadState === "error" ? "error" : "empty"
            icon: root.loadState === "loading" ? "sync" : root.loadState === "error" ? "error_outline" : "lan"
            title: root.loadState === "loading" ? qsTr("Leyendo los puertos…")
                : root.loadState === "error" ? qsTr("No se pudo leer la lista de puertos")
                : qsTr("Nada escucha en este equipo")
            detail: root.loadState === "error"
                ? (root.errorText !== "" ? root.errorText : qsTr("Comprueba que cortetsu-hardware-probe esté instalado."))
                : ""
            actionLabel: root.loadState === "error" ? qsTr("Reintentar") : qsTr("Volver a leer")
            actionIcon: "refresh"
            onActivated: root.refreshRequested()
        }

        CortetsuText {
            objectName: "portsStale"
            width: parent.width
            visible: root.loadState === "ready" && root.stale
            text: qsTr("La última lectura falló; se muestra la anterior.")
            color: CortetsuDesign.colorWarning
            textSize: CortetsuTypography.labelSmallPx
            wrapMode: Text.WordWrap
        }

        ListView {
            id: list
            objectName: "portsList"
            width: parent.width
            height: Math.min(contentHeight, Math.max(CortetsuDesign.twoLineRowHeight, root.availableHeight - root.padding * 2 - root.chrome))
            visible: root.loadState === "ready" && root.ports.length > 0
            clip: true
            interactive: contentHeight > height
            model: root.ports
            currentIndex: root.selectedIndex
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) root.revealRequested()
            keyNavigationEnabled: false
            boundsBehavior: Flickable.StopAtBounds

            Accessible.role: Accessible.List
            Accessible.name: qsTr("Puertos en escucha")

            Keys.onPressed: event => {
                if (event.modifiers !== Qt.NoModifier)
                    return;
                const moves = event.key === Qt.Key_Down || event.key === Qt.Key_Up
                    || event.key === Qt.Key_J || event.key === Qt.Key_K;
                // A held key only moves; it never repeats a jump or a refresh.
                if (event.isAutoRepeat && !moves) {
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    root.move(1);
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    root.move(-1);
                } else if (event.key === Qt.Key_C) {
                    root.copy();
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.jump();
                } else if (event.key === Qt.Key_A) {
                    root.refreshRequested();
                } else {
                    return;
                }
                event.accepted = true;
            }

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool chosen: Ports.key(modelData) === root.selectedKey
                readonly property bool open: Ports.exposed(modelData)

                width: list.width
                height: CortetsuDesign.twoLineRowHeight

                Accessible.role: Accessible.ListItem
                Accessible.name: `${Ports.title(row.modelData)}, ${Ports.detail(row.modelData)}${row.open ? ", " + qsTr("expuesto") : ""}`
                Accessible.selected: row.chosen

                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusSmall
                    color: row.chosen ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.76) : "transparent"
                }
                Rectangle {
                    visible: row.chosen && list.activeFocus
                    width: 3
                    height: parent.height - CortetsuDesign.spacingCompact * 2
                    anchors.verticalCenter: parent.verticalCenter
                    radius: width / 2
                    color: CortetsuDesign.colorIndicator
                }

                // Exposure is told by icon and word, not by colour alone.
                CortetsuIcon {
                    id: rowIcon
                    anchors.left: parent.left
                    anchors.leftMargin: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.open ? "public" : "lock"
                    iconSize: CortetsuTypography.iconMediumPx
                    color: row.open ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurfaceVariant
                }

                Column {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: CortetsuDesign.spacingStandard
                    anchors.right: parent.right
                    anchors.rightMargin: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: CortetsuDesign.spacingUnit

                    CortetsuText {
                        width: parent.width
                        text: Ports.title(row.modelData)
                        textSize: CortetsuTypography.bodyPx
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                    CortetsuText {
                        width: parent.width
                        text: Ports.detail(row.modelData)
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.bodySmallPx
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selectedKey = Ports.key(row.modelData);
                        list.forceActiveFocus();
                    }
                }
            }
        }

        CortetsuText {
            objectName: "portsTruncated"
            width: parent.width
            visible: root.loadState === "ready" && root.truncated
            text: qsTr("Hay más puertos de los que caben en la lista; se muestran los primeros, con los expuestos antes.")
            color: CortetsuDesign.colorOnSurfaceMuted
            textSize: CortetsuTypography.labelSmallPx
            wrapMode: Text.WordWrap
        }

        Row {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            readonly property real cell: (width - spacing * 2) / 3

            CortetsuButton {
                objectName: "portCopy"
                width: parent.cell
                disabled: !root.selected
                icon: root.copiedKey !== "" && root.copiedKey === root.selectedKey ? "check" : "content_copy"
                label: qsTr("Copiar")
                tooltipText: qsTr("C: copia la dirección y el puerto")
                onClicked: root.copy()
            }
            CortetsuButton {
                objectName: "portJump"
                width: parent.cell
                disabled: !root.canJump
                icon: "memory"
                label: qsTr("Proceso")
                tooltipText: root.canJump ? qsTr("Intro: abre %1 en Procesos").arg(root.selected.process || root.selected.pid)
                    : qsTr("Solo se pueden abrir tus propios procesos")
                onClicked: root.jump()
            }
            CortetsuButton {
                objectName: "portRefresh"
                width: parent.cell
                icon: "sync"
                label: qsTr("Actualizar")
                tooltipText: qsTr("A")
                onClicked: root.refreshRequested()
            }
        }
    }
}
