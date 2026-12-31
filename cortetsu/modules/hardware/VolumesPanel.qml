pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "summary"
import "Format.js" as Format
import "Volumes.js" as Volumes
import Quickshell
import Quickshell.Io

// F5 H-1: USB sticks, cards and other removable volumes. The probe lists them
// (lsblk) and acts on them (udisksctl, no root); this panel only shows them.
// It lives as long as the page is on screen: the list is read when it opens,
// after each action and when udev reports a block device change, never on a
// timer. Up/Down choose, Enter mounts or unmounts, E ejects (twice when it is
// mounted), A refreshes.
Panel {
    id: root

    // The height the page leaves for this panel; the list scrolls inside it.
    property real availableHeight: 360

    property string loadState: "loading"
    property string errorText: ""
    property var volumes: []
    property string selectedDevice: ""
    property string status: ""
    property string busyDevice: ""
    // Ejecting a mounted volume takes a second press within a few seconds.
    property string ejectArmedDevice: ""
    property bool refreshQueued: false

    readonly property string probe: Quickshell.env("HOME") + "/.local/bin/cortetsu-hardware-probe"
    readonly property int selectedIndex: Volumes.indexOf(volumes, selectedDevice)
    readonly property var selected: selectedIndex >= 0 ? volumes[selectedIndex] : null
    readonly property bool working: busyDevice !== ""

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

    function refresh(): void {
        if (lister.running) {
            refreshQueued = true;
            return;
        }
        lastRefresh = Date.now();
        lister.running = true;
    }

    function titleOf(volume): string {
        return volume?.title || volume?.device || "";
    }

    function applyList(result): void {
        loadState = result.state;
        errorText = result.error;
        volumes = result.volumes;
        // The choice follows the device, not the row: it survives a refresh
        // and falls to the first volume only when its own device left.
        if (Volumes.indexOf(volumes, selectedDevice) < 0)
            selectedDevice = volumes.length > 0 ? volumes[0].device : "";
        if (ejectArmedDevice !== "" && Volumes.indexOf(volumes, ejectArmedDevice) < 0)
            ejectArmedDevice = "";
    }

    function move(delta): void {
        if (volumes.length === 0)
            return;
        const at = Math.max(0, Math.min(volumes.length - 1, (selectedIndex < 0 ? 0 : selectedIndex) + delta));
        selectedDevice = volumes[at].device;
        list.positionViewAtIndex(at, ListView.Contain);
    }

    function toggleMount(): void {
        if (!selected || working)
            return;
        run(selected.mounted ? "unmount" : "mount", selected);
    }

    // Ejecting something that is mounted asks again: programs may still be
    // writing to it. A drive with nothing mounted is safe to power off at once.
    // Ejecting unmounts every volume of the drive, so a mounted sibling asks too.
    function driveMounted(volume): bool {
        return volumes.some(v => v.drive === volume.drive && v.mounted);
    }

    function eject(): void {
        if (!selected || working)
            return;
        if (driveMounted(selected) && ejectArmedDevice !== selected.device) {
            ejectArmedDevice = selected.device;
            disarm.restart();
            return;
        }
        ejectArmedDevice = "";
        run("eject", selected);
    }

    function run(action, volume): void {
        actor.action = action;
        actor.volume = volume;
        actor.exitCode = null;
        actor.output = null;
        // The probe reads lsblk again and refuses what is no longer a
        // removable volume, so a stale row cannot reach another device.
        actor.command = [probe, "--volume", `${action}:${volume.device}`, ...(volume.identity ? ["--identity", volume.identity] : [])];
        busyDevice = volume.device;
        status = action === "mount" ? qsTr("Montando %1…").arg(titleOf(volume))
            : action === "unmount" ? qsTr("Desmontando %1…").arg(titleOf(volume))
            : qsTr("Expulsando %1…").arg(titleOf(volume));
        actor.running = true;
    }

    Component.onCompleted: refresh()
    onSelectedDeviceChanged: ejectArmedDevice = ""

    // startup inventory: cortetsu:hardware-volumes-list
    Process {
        id: lister
        command: [root.probe, "--volumes"]
        // Exit code and stdout arrive in either order (null = not yet).
        property var exitCode: null
        property var output: null
        property bool answered: true
        stdout: StdioCollector {
            onStreamFinished: { lister.output = text; lister.report(); }
        }
        onRunningChanged: if (running) { exitCode = null; output = null; answered = false; } else guard.restart()
        onExited: code => { lister.exitCode = code; lister.report(); }
        // A process that never started (or died without a word) leaves neither
        // an exit code nor output: that is an error, not an endless "loading".
        property Timer guard: Timer {
            interval: 1500
            onTriggered: if (!lister.answered) {
                lister.exitCode = null;
                lister.output = null;
                lister.answered = true;
                root.applyList(Volumes.parseList(1, ""));
            }
        }
        function report(): void {
            if (exitCode === null || output === null)
                return;
            const result = Volumes.parseList(exitCode, output);
            answered = true;
            exitCode = null;
            output = null;
            root.applyList(result);
            if (root.refreshQueued) {
                root.refreshQueued = false;
                root.refresh();
            }
        }
    }

    // startup inventory: cortetsu:hardware-volumes-action
    Process {
        id: actor
        property string action: ""
        property var volume: null
        property var exitCode: null
        property var output: null
        stdout: StdioCollector {
            onStreamFinished: { actor.output = text; actor.report(); }
        }
        onExited: code => { actor.exitCode = code; actor.report(); }
        onRunningChanged: if (!running) lost.restart()
        // busyDevice is released even when the probe never started.
        property Timer lost: Timer {
            interval: 1500
            onTriggered: if (root.busyDevice !== "") {
                actor.exitCode = 1;
                actor.output = "";
                actor.report();
            }
        }
        function report(): void {
            // Exit code and stdout arrive in either order.
            if (exitCode === null || output === null)
                return;
            const result = Volumes.parseAction(exitCode, output);
            const title = root.titleOf(volume);
            exitCode = null;
            output = null;
            lost.stop();
            root.busyDevice = "";
            const named = d => root.titleOf(root.volumes.find(v => v.device === d) ?? { device: d });
            root.status = Volumes.message(action, result.outcome, title, result.mountpoint, result.detail);
            const partial = Volumes.partial(result.unmounted, result.blocked, named, result.outcome);
            if (partial !== "" && result.outcome !== "ok")
                root.status = `${partial}. ${root.status}`;
            root.refresh();
        }
    }

    // udev says when a device appears, goes or changes; this process is idle
    // otherwise. It stops with the panel. Without udevadm the list still
    // refreshes after each action and with "Actualizar".
    // startup inventory: cortetsu:hardware-volumes-watch
    Process {
        id: watcher
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        running: true
        stdout: SplitParser {
            onRead: line => { if (line.startsWith("UDEV")) root.scheduleRefresh(); }
        }
    }

    // One plug makes several events (disk, partitions): one refresh for them.
    // Events that keep arriving never push the refresh back, and refreshes
    // are at least two seconds apart.
    property double lastRefresh: 0
    function scheduleRefresh(): void {
        if (settle.running)
            return;
        settle.interval = Math.max(500, 2000 - (Date.now() - lastRefresh));
        settle.start();
    }
    Timer {
        id: settle
        onTriggered: root.refresh()
    }

    Timer {
        id: disarm
        interval: 4000
        onTriggered: root.ejectArmedDevice = ""
    }

    Column {
        id: body
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        SummaryLabel {
            icon: "usb"
            text: qsTr("Unidades extraíbles")
            detail: root.loadState === "ready" && root.volumes.length > 0
                ? qsTr("%1 conectadas").arg(root.volumes.length) : ""
        }

        CortetsuStateMessage {
            objectName: "volumesState"
            width: parent.width
            visible: root.loadState !== "ready" || root.volumes.length === 0
            kind: root.loadState === "loading" ? "loading" : root.loadState === "error" ? "error" : "empty"
            icon: root.loadState === "loading" ? "sync" : root.loadState === "error" ? "error_outline" : "usb_off"
            title: root.loadState === "loading" ? qsTr("Buscando unidades…")
                : root.loadState === "error" ? qsTr("No se pudo leer la lista de unidades")
                : qsTr("No hay unidades extraíbles")
            detail: root.loadState === "error"
                ? (root.errorText !== "" ? root.errorText : qsTr("Comprueba que lsblk funcione."))
                : root.loadState === "ready"
                    ? qsTr("Conecta una memoria USB o una tarjeta. Los discos del sistema no aparecen aquí.") : ""
            // Empty has no button: udev shows the device as soon as it is there.
            actionLabel: root.loadState === "error" ? qsTr("Reintentar") : ""
            actionIcon: "refresh"
            onActivated: root.refresh()
        }

        ListView {
            id: list
            objectName: "volumesList"
            width: parent.width
            height: Math.min(contentHeight, Math.max(CortetsuDesign.twoLineRowHeight, root.availableHeight - root.padding * 2 - root.chrome))
            visible: root.loadState === "ready" && root.volumes.length > 0
            clip: true
            interactive: contentHeight > height
            model: root.volumes
            currentIndex: root.selectedIndex
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) root.revealRequested()
            keyNavigationEnabled: false
            boundsBehavior: Flickable.StopAtBounds

            Accessible.role: Accessible.List
            Accessible.name: qsTr("Unidades extraíbles")

            Keys.onPressed: event => {
                if (event.modifiers !== Qt.NoModifier)
                    return;
                // A held key must not mount, unmount or eject again; only
                // moving may repeat.
                const moves = event.key === Qt.Key_Down || event.key === Qt.Key_Up
                    || event.key === Qt.Key_J || event.key === Qt.Key_K;
                if (event.isAutoRepeat && !moves) {
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    root.move(1);
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    root.move(-1);
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.toggleMount();
                } else if (event.key === Qt.Key_E) {
                    root.eject();
                } else if (event.key === Qt.Key_A) {
                    root.refresh();
                } else {
                    return;
                }
                event.accepted = true;
            }

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool chosen: modelData.device === root.selectedDevice

                width: list.width
                height: CortetsuDesign.twoLineRowHeight

                Accessible.role: Accessible.ListItem
                Accessible.name: `${root.titleOf(row.modelData)}, ${Volumes.detail(row.modelData, Format.bytes)}`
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

                CortetsuIcon {
                    id: rowIcon
                    anchors.left: parent.left
                    anchors.leftMargin: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter
                    text: Volumes.icon(row.modelData)
                    iconSize: CortetsuTypography.iconMediumPx
                    color: CortetsuDesign.colorOnSurfaceVariant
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
                        text: root.titleOf(row.modelData)
                        textSize: CortetsuTypography.bodyPx
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        width: parent.width
                        text: Volumes.detail(row.modelData, Format.bytes)
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.bodySmallPx
                        elide: Text.ElideMiddle
                    }
                    CortetsuProgressBar {
                        width: parent.width
                        visible: row.modelData.mounted && row.modelData.usage !== null && row.modelData.usage !== undefined
                        value: Format.fraction(row.modelData.usage)
                        barHeight: 4
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selectedDevice = row.modelData.device;
                        list.forceActiveFocus();
                    }
                }
            }
        }

        CortetsuText {
            objectName: "volumesStatus"
            width: parent.width
            readonly property bool armed: root.ejectArmedDevice !== "" && root.ejectArmedDevice === root.selectedDevice
            visible: text.length > 0
            text: armed
                ? qsTr("%1 está montado. Pulsa Expulsar otra vez para desmontarlo y apagarlo; se perderá lo que aún no se haya escrito.")
                    .arg(root.titleOf(root.selected))
                : root.status
            color: armed ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceMuted
            textSize: CortetsuTypography.labelSmallPx
            wrapMode: Text.WordWrap
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        Row {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            readonly property real cell: (width - spacing * 2) / 3

            CortetsuButton {
                objectName: "volumeMount"
                width: parent.cell
                disabled: !root.selected || root.working
                icon: root.selected?.mounted ? "link_off" : "link"
                label: root.selected?.mounted ? qsTr("Desmontar") : qsTr("Montar")
                tooltipText: qsTr("Intro")
                onClicked: root.toggleMount()
            }
            CortetsuButton {
                objectName: "volumeEject"
                width: parent.cell
                disabled: !root.selected || root.working
                danger: root.ejectArmedDevice !== "" && root.ejectArmedDevice === root.selectedDevice
                icon: "usb_off"
                label: danger ? qsTr("Confirmar") : qsTr("Expulsar")
                tooltipText: qsTr("E: desmonta y apaga la unidad para retirarla")
                onClicked: root.eject()
            }
            CortetsuButton {
                objectName: "volumeRefresh"
                width: parent.cell
                disabled: root.working
                icon: "sync"
                label: qsTr("Actualizar")
                tooltipText: qsTr("A")
                onClicked: root.refresh()
            }
        }
    }
}
