pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "CenterNav.js" as Nav

// The options of the section on screen: its switch, its extras, its alerts and
// whatever the section adds (its account).
FocusScope {
    id: root

    required property var center
    required property var section

    readonly property var names: ({
        "INT-DEV-06": { title: qsTr("Detalle de cada CVE"), detail: qsTr("Pregunta a OSV por el identificador del CVE") },
        "INT-INFO-02": { title: qsTr("Mapa y búsqueda de lugares"), detail: qsTr("OpenStreetMap recibe lo que busques") }
    })
    readonly property var alerts: ({
        "INT-DEV-01": { title: qsTr("Avisar con el Centro cerrado"), detail: qsTr("Consulta tus notificaciones de GitHub de vez en cuando") },
        "INT-DEV-02": { title: qsTr("Avisar con el Centro cerrado"), detail: qsTr("Consulta si falló un despliegue de vez en cuando") }
    })

    component Line: Item {
        id: line
        property string title
        property string detail
        property bool checked
        property bool off: false
        signal toggled(bool checked)
        width: parent?.width ?? 0
        implicitHeight: texts.implicitHeight + 20
        Column {
            id: texts
            anchors { left: parent.left; right: toggle.left; rightMargin: CortetsuDesign.spacingStandard; verticalCenter: parent.verticalCenter }
            spacing: 2
            CortetsuText { width: parent.width; text: line.title; wrapMode: Text.WordWrap }
            CortetsuText { width: parent.width; visible: text.length > 0; text: line.detail; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant; wrapMode: Text.WordWrap }
        }
        CortetsuToggle {
            id: toggle
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            accessibleName: line.title
            checked: line.checked
            disabled: line.off
            onToggled: checked => line.toggled(checked)
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: column.implicitHeight
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: column
            width: parent.width
            spacing: CortetsuDesign.spacingCompact

            CortetsuText { text: qsTr("Opciones"); textSize: CortetsuTypography.titleSmallPx; font.weight: Font.DemiBold }
            Line {
                objectName: "optionSwitch"
                title: root.section.title
                detail: checked ? qsTr("Apagarla corta sus procesos y conexiones") : qsTr("Apagada no hace nada")
                checked: root.center.sectionOn(root.section.id)
                onToggled: on => on ? root.center.turnOn(root.section.ids[0]) : CortetsuConfig.setIntegrationEnabled(root.section.ids[0], false)
            }
            CortetsuText {
                objectName: "optionProof"
                width: parent.width
                visible: text.length > 0
                text: Nav.proof(root.section.id)
                textSize: CortetsuTypography.labelMediumPx
                color: CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: root.section.ids.slice(1).filter(id => root.names[id])
                Line {
                    required property string modelData
                    title: root.names[modelData].title
                    detail: root.names[modelData].detail
                    off: !root.center.sectionOn(root.section.id)
                    checked: CortetsuConfig.integrationEnabled(modelData)
                    onToggled: on => CortetsuConfig.setIntegrationEnabled(modelData, on)
                }
            }
            Repeater {
                model: root.section.ids.filter(id => root.alerts[id])
                Line {
                    required property string modelData
                    objectName: "optionAlerts"
                    title: root.alerts[modelData].title
                    detail: root.alerts[modelData].detail
                    off: !root.center.sectionOn(root.section.id)
                    checked: CortetsuConfig.integrationAlerts.includes(modelData)
                    onToggled: on => CortetsuConfig.setIntegrationAlerts(modelData, on)
                }
            }
            Loader {
                width: parent.width
                active: !!root.center.page?.optionsComponent
                sourceComponent: root.center.page?.optionsComponent ?? null
            }
        }
    }
}
