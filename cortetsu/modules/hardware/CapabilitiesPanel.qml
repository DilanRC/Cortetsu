pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography
import "Capabilities.js" as Capabilities
import "summary"

// «Qué puede hacer este equipo»: read when it is opened and when asked again.
Panel {
    id: root

    property bool open: false
    property var read: null
    height: body.implicitHeight + padding * 2

    function look(): void {
        if (!probe.running)
            probe.running = true;
    }

    // startup inventory: cortetsu:hardware-capabilities
    Process {
        id: probe
        command: [Quickshell.env("HOME") + "/.local/bin/cortetsu-hardware-probe", "--capabilities"]
        stdout: StdioCollector { id: answer }
        onExited: code => root.read = Capabilities.parse(code, answer.text)
    }

    Column {
        id: body
        width: parent.width
        spacing: CortetsuDesign.spacingCompact

        SummaryLabel { icon: "fact_check"; text: qsTr("Qué puede hacer este equipo") }
        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: !root.open ? qsTr("Qué servicios responden, cuáles no tienen permiso y qué hacer con cada uno")
                : root.read === null ? qsTr("Comprobando…")
                : root.read.state === "error" ? qsTr("No se pudo comprobar")
                : qsTr("Comprobado a las %1").arg(Qt.formatTime(new Date(root.read.time), CortetsuRegional.clockPattern))
            textSize: CortetsuTypography.bodySmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        Repeater {
            model: root.open ? root.read?.rows ?? [] : []
            delegate: Column {
                id: row
                required property var modelData
                objectName: `capability-${modelData.id}`
                width: body.width
                spacing: 2
                FactRow { width: parent.width; label: row.modelData.name; value: row.modelData.stateText }
                CortetsuText {
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: row.modelData.step
                    textSize: CortetsuTypography.bodySmallPx
                    color: row.modelData.attention ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                }
            }
        }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuButton {
                objectName: "capabilitiesToggle"
                compact: true
                icon: root.open ? "expand_less" : "expand_more"
                label: root.open ? qsTr("Cerrar") : qsTr("Comprobar")
                onClicked: {
                    root.open = !root.open;
                    if (root.open)
                        root.look();
                }
            }
            CortetsuButton {
                objectName: "capabilitiesAgain"
                visible: root.open
                compact: true
                icon: "refresh"
                label: qsTr("Volver a comprobar")
                onClicked: root.look()
            }
        }
    }
}
