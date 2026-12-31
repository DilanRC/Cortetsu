pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import "../../components"
import "../../services"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography
import "ShellDiagnosis.js" as Diagnosis
import "summary"

// «Diagnóstico de Cortetsu»: what the shell itself costs. Closed by default;
// open, it reads every five seconds, and folding it or leaving the page ends
// the probe. The copy is the text on screen, seen before it is copied.
Panel {
    id: root

    property bool open: false
    property var reading: null
    readonly property bool sampling: open && visible
    // Read only while open: naming a service here creates it.
    readonly property var usage: !open ? [] : [
        { name: qsTr("Procesador"), consumers: Cpu.consumers },
        { name: qsTr("Tarjetas gráficas"), consumers: Gpu.consumers },
        { name: qsTr("Memoria"), consumers: Memory.consumers },
        { name: qsTr("Disco"), consumers: Storage.consumers },
        { name: qsTr("Red"), consumers: NetworkUsage.consumers },
        { name: qsTr("Visualizador de sonido"), consumers: CortetsuSpectrum.consumers }
    ]
    readonly property var rows: open ? Diagnosis.rows(reading, usage, {
        count: CortetsuHypr.clientsQueryCount,
        average: Math.round(CortetsuHypr.clientsQueryTotalMs / Math.max(1, CortetsuHypr.clientsQueryCount)),
        max: CortetsuHypr.clientsQueryMaxMs
    }) : []
    readonly property var groups: rows.map(row => row.group).filter((group, index, all) => all.indexOf(group) === index)

    height: body.implicitHeight + padding * 2
    onSamplingChanged: if (!sampling) reading = null

    // startup inventory: cortetsu:shell-diagnosis (while the section is open)
    WatchProcess {
        id: probe
        command: [StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.local/bin/cortetsu-hardware-probe", "--self", String(Quickshell.processId), "--watch", "5"]
        active: root.sampling
        onSample: reading => root.reading = reading
    }

    Column {
        id: body
        width: parent.width
        spacing: CortetsuDesign.spacingCompact

        SummaryLabel { icon: "monitor_heart"; text: qsTr("Diagnóstico de Cortetsu") }

        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: root.open ? qsTr("Se actualiza cada 5 segundos mientras esté abierto. No guarda ni envía nada.")
                : qsTr("Memoria, procesos y lecturas en marcha del propio shell. No mide nada hasta abrirlo.")
            textSize: CortetsuTypography.bodySmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }

        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuButton {
                objectName: "diagnosisToggle"
                compact: true
                icon: root.open ? "expand_less" : "expand_more"
                label: root.open ? qsTr("Cerrar") : qsTr("Ver diagnóstico")
                onClicked: root.open = !root.open
            }
            CortetsuButton {
                id: copy
                objectName: "diagnosisCopy"
                property bool copied: false
                visible: root.rows.length > 0
                compact: true
                icon: copied ? "check" : "content_copy"
                label: copied ? qsTr("Copiado") : qsTr("Copiar lo que se ve")
                onClicked: {
                    Quickshell.clipboardText = Diagnosis.report(root.rows);
                    copied = true;
                    reset.restart();
                }
                Timer { id: reset; interval: 2000; onTriggered: copy.copied = false }
            }
        }

        CortetsuText {
            visible: root.open && root.rows.length === 0
            text: root.reading?.error ? qsTr("No se pudo leer el proceso del shell") : qsTr("Leyendo…")
            color: CortetsuDesign.colorOnSurfaceVariant
        }

        Repeater {
            model: root.groups
            delegate: Column {
                id: group
                required property string modelData
                width: body.width
                CortetsuText {
                    topPadding: CortetsuDesign.spacingCompact
                    text: group.modelData
                    textSize: CortetsuTypography.labelSmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
                Repeater {
                    model: root.rows.filter(row => row.group === group.modelData)
                    delegate: FactRow {
                        required property var modelData
                        width: group.width
                        label: modelData.label
                        value: modelData.value
                        tooltipText: modelData.note || (modelData.value.length > 40 ? modelData.value : "")
                    }
                }
            }
        }
    }
}
