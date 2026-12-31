pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../services"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography

// What the scene on trial changes, leaves out and cannot decide by itself.
ColumnLayout {
    id: root

    readonly property var plan: DesktopScenes.plan
    spacing: CortetsuDesign.spacingCompact

    CortetsuText {
        Layout.fillWidth: true
        text: qsTr("Vista previa de «%1»").arg(DesktopScenes.trial?.label ?? "")
        textSize: CortetsuTypography.bodyPx
        font.weight: Font.DemiBold
        wrapMode: Text.Wrap
    }
    // One part per monitor. Three or more start folded: the count is enough to
    // know where to look.
    Repeater {
        id: parts
        readonly property var list: root.plan ? DesktopScenes.describeOutputs(root.plan) : []
        model: list.length
        delegate: ColumnLayout {
            id: part
            required property int index
            readonly property var output: parts.list[index] ?? { name: "", title: "", changes: 0, lines: [] }
            property bool open: parts.list.length < 3 || output.name === ""
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact / 2

            CortetsuButton {
                objectName: `scenePart-${part.output.name}`
                visible: parts.list.length > 1
                compact: true
                icon: part.open ? "expand_less" : "expand_more"
                label: part.output.changes > 0 ? qsTr("%1: %2").arg(part.output.title).arg(part.output.changes === 1 ? qsTr("1 cambio") : qsTr("%1 cambios").arg(part.output.changes)) : part.output.title
                Accessible.name: part.open ? qsTr("Ocultar los cambios de %1").arg(part.output.title) : qsTr("Ver los cambios de %1").arg(part.output.title)
                onClicked: part.open = !part.open
            }
            Repeater {
                model: part.open ? part.output.lines : []
                delegate: CortetsuText {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    textSize: CortetsuTypography.bodySmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    wrapMode: Text.Wrap
                }
            }
        }
    }
    Repeater {
        model: root.plan?.ask ?? []
        delegate: Flow {
            id: ask
            required property string modelData
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact
            Repeater {
                model: DesktopScenes.outputs.filter(output => !Object.values(root.plan?.assign ?? {}).includes(output.name))
                delegate: CortetsuButton {
                    required property var modelData
                    objectName: `sceneRole-${ask.modelData}-${modelData.name}`
                    compact: true
                    icon: "monitor"
                    label: modelData.model ? `${modelData.name} · ${modelData.model}` : modelData.name
                    Accessible.name: qsTr("%1 es la %2").arg(label).arg(DesktopScenes.roleLabel(ask.modelData))
                    onClicked: DesktopScenes.choose(ask.modelData, modelData.name)
                }
            }
        }
    }
    CortetsuButton {
        objectName: "sceneCancel"
        compact: true
        icon: "close"
        label: qsTr("Descartar")
        tooltipText: qsTr("Volver al escritorio de antes (Escape)")
        onClicked: DesktopScenes.cancel()
    }
    CortetsuDivider { Layout.fillWidth: true }
}
