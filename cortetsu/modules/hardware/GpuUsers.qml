pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"
import "../../services"
import "../../theme"
import "GpuUsers.js" as GpuUsers

// Which programs have the NVIDIA card open and why it is awake. Read when the
// page opens and with «Actualizar»: nothing repeats, and a card that sleeps is
// not woken (cortetsu-hardware-probe reads /proc and sysfs).
Column {
    id: root

    property var reading: ({ state: "loading", users: [] })
    property string notice: ""
    readonly property string helper: `${Quickshell.env("HOME")}/.local/bin/cortetsu-hardware-probe`
    signal processRequested(int pid, real startTicks)

    visible: reading.state !== "absent"
    spacing: CortetsuDesign.spacingCompact

    function refresh(): void {
        if (!probe.running)
            probe.running = true;
    }
    Component.onCompleted: refresh()

    // startup inventory: cortetsu:hardware-gpu-users
    Process {
        id: probe
        command: [root.helper, "--gpu-users"]
        stdout: StdioCollector { id: users }
        onExited: code => root.reading = GpuUsers.parse(code, users.text)
        // A probe that never started exits without a code.
        onRunningChanged: if (!running && root.reading.state === "loading") Qt.callLater(() => {
            if (!probe.running && root.reading.state === "loading")
                root.reading = GpuUsers.parse(1, "");
        })
    }
    // startup inventory: cortetsu:hardware-free-ollama
    Process {
        id: freeing
        command: [root.helper, "--free-ollama"]
        stdout: StdioCollector { id: freed }
        onExited: code => {
            root.notice = GpuUsers.freed(code, freed.text);
            root.refresh();
        }
    }

    CortetsuSectionHeader { title: qsTr("Quién usa la NVIDIA") }
    CortetsuText {
        objectName: "gpuVerdict"
        width: root.width
        wrapMode: Text.Wrap
        text: root.reading.state === "loading" ? qsTr("Leyendo…")
            : root.reading.state === "error" ? qsTr("No se pudo leer quién la usa")
            : GpuUsers.verdict(root.reading)
        color: CortetsuDesign.colorOnSurfaceVariant
    }
    Repeater {
        model: root.reading.users
        delegate: CortetsuListRow {
            required property var modelData
            objectName: "gpuUser"
            width: root.width
            icon: ProcessIcons.processGlyph(modelData)
            iconSource: ProcessIcons.processSource(modelData)
            title: modelData.name
            subtitle: GpuUsers.detail(modelData)
            tooltipText: modelData.mine ? qsTr("Ver en Procesos") : ""
            disabled: !modelData.mine
            onClicked: root.processRequested(modelData.pid, modelData.start_ticks ?? -1)
        }
    }
    Flow {
        width: root.width
        spacing: CortetsuDesign.spacingCompact

        CortetsuButton {
            objectName: "gpuRefresh"
            compact: true
            icon: "refresh"
            label: qsTr("Actualizar")
            disabled: probe.running
            onClicked: {
                root.notice = "";
                root.refresh();
            }
        }
        CortetsuButton {
            objectName: "gpuFreeOrbital"
            visible: Orbital.anyRunning && GpuUsers.has(root.reading, "linux-wallpaper")
            compact: true
            icon: "wallpaper"
            label: qsTr("Detener los fondos animados")
            onClicked: {
                for (const monitor of Object.keys(Orbital.outputs))
                    Orbital.stop(monitor);
                later.restart();
            }
        }
        CortetsuButton {
            objectName: "gpuFreeOllama"
            visible: GpuUsers.has(root.reading, "ollama")
            compact: true
            icon: "eject"
            label: freeing.running ? qsTr("Liberando…") : qsTr("Liberar los modelos de Ollama")
            disabled: freeing.running
            onClicked: freeing.running = true
        }
    }
    CortetsuText {
        objectName: "gpuNotice"
        visible: text.length > 0
        width: root.width
        wrapMode: Text.Wrap
        text: root.notice
    }
    // The renderers take a moment to leave the card.
    Timer {
        id: later
        interval: 1500
        onTriggered: root.refresh()
    }
}
