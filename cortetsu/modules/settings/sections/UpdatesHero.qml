pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// The head of Actualizar el sistema: which system, how many packages wait and
// how much they weigh. It is what the page answers at a glance, so it is
// visible also before the first check and when nothing is pending.
CortetsuHero {
    id: root

    // idle | running | ready | error (UpdatesSection.checkState)
    property string checkState: "idle"
    property bool partial: false
    property int pending: 0
    property real download: 0
    property date checkedAt: new Date()
    // The native upgrade, when one runs (SystemUpgrade.status).
    property var run: null
    property string distro: qsTr("Arch Linux")

    readonly property bool upgrading: !!run && run.state === "running"
    readonly property string headline: upgrading ? qsTr("Actualización en curso")
        : checkState === "running" ? qsTr("Consultando…")
        : checkState === "error" ? qsTr("Sin respuesta")
        : checkState === "idle" ? qsTr("Sin comprobar")
        : pending > 0 ? qsTr("%n pendientes", "", pending)
        : partial ? qsTr("Consulta incompleta") : qsTr("Al día")
    readonly property var stats: upgrading ? [
        { label: qsTr("Progreso"), value: `${run.percent} %` },
        { label: qsTr("Paquetes"), value: String(run.packages.length) },
        { label: qsTr("Descarga"), value: UpgradeModel.size(run.download) }
    ] : [
        { label: qsTr("Paquetes"), value: checkState === "ready" ? String(pending) : "—" },
        { label: qsTr("Descarga oficial"), value: checkState === "ready" ? UpgradeModel.size(download) : "—" },
        { label: qsTr("Comprobado"), value: checkState === "ready" ? Qt.formatTime(checkedAt, "HH:mm") : "—" }
    ]

    objectName: "updatesHero"
    padding: CortetsuDesign.spacingSpacious

    FileView {
        path: "/etc/os-release"
        printErrors: false
        onLoaded: {
            const match = /^PRETTY_NAME="?([^"\n]*)"?$/m.exec(text());
            if (match && match[1])
                root.distro = match[1];
        }
    }

    RowLayout {
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        ColumnLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingUnit

            CortetsuText {
                text: qsTr("Actualizaciones del sistema")
                textSize: CortetsuTypography.titleLargePx
                font.family: CortetsuDesign.fontHeading
                font.weight: CortetsuDesign.headingWeight
            }
            CortetsuText {
                Layout.fillWidth: true
                text: root.distro
                textSize: CortetsuTypography.bodyPx
                opacity: 0.75
                elide: Text.ElideRight
            }
        }

        Rectangle {
            objectName: "updatesState"
            implicitWidth: stateText.implicitWidth + 20
            implicitHeight: stateText.implicitHeight + 10
            radius: CortetsuDesign.materialStyle === 2 ? CortetsuDesign.radiusSmall : height / 2
            color: root.pending > 0 || root.upgrading ? Qt.alpha(CortetsuDesign.colorPrimary, 0.22)
                : Qt.alpha(CortetsuDesign.colorSurface, 0.75)

            CortetsuText {
                id: stateText
                anchors.centerIn: parent
                text: root.headline
                textSize: CortetsuTypography.labelLargePx
                font.weight: Font.DemiBold
            }
        }
    }

    RowLayout {
        width: parent.width
        spacing: CortetsuDesign.spacingSpacious
        uniformCellSizes: true

        Repeater {
            model: root.stats

            ColumnLayout {
                id: stat
                required property var modelData
                Layout.fillWidth: true
                spacing: 0

                CortetsuText {
                    text: stat.modelData.label
                    textSize: CortetsuTypography.labelMediumPx
                    opacity: 0.7
                }
                CortetsuText {
                    text: stat.modelData.value
                    textSize: CortetsuTypography.displaySmallPx
                    font.family: CortetsuDesign.fontHeading
                    font.weight: CortetsuDesign.headingWeight
                }
            }
        }
    }
}
