pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../services"
import "../../../components"
import "../controls"
import "../../../theme"
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// Progress of the native upgrade (SystemUpgrade.status): phase, percentage,
// bytes, speed and time left, then what to do after (reboot, .pacnew).
// Shown while a run is known, also after reopening Ajustes.
SettingsGroup {
    id: root
    objectName: "upgradeProgress"
    readonly property var run: SystemUpgrade.status
    visible: !!run
    title: !run ? "" : run.state === "done" ? qsTr("Actualización terminada")
        : run.state === "failed" ? qsTr("La actualización falló")
        : SystemUpgrade.stale ? qsTr("Sin noticias de la actualización")
        : qsTr("Actualizando el sistema")
    icon: !run ? "" : run.state === "done" ? "check_circle" : run.state === "failed" || SystemUpgrade.stale ? "error" : "downloading"

    ColumnLayout {
        Layout.fillWidth: true
        Layout.margins: CortetsuDesign.spacingCompact
        spacing: CortetsuDesign.spacingCompact
        visible: !!root.run

        RowLayout {
            Layout.fillWidth: true
            CortetsuText {
                Layout.fillWidth: true
                readonly property var run: SystemUpgrade.status
                text: !run ? "" : ({
                    sync: qsTr("Sincronizando las bases de datos"), resolve: qsTr("Resolviendo dependencias"),
                    download: qsTr("Descargando paquetes"), verify: qsTr("Verificando firmas e integridad"),
                    install: qsTr("Instalando paquetes"), hooks: qsTr("Ejecutando tareas posteriores"),
                    check: qsTr("Comprobando el resultado"), done: qsTr("Sistema al día"), failed: run.error
                })[run.phase] ?? ""
                elide: Text.ElideRight
            }
            CortetsuText {
                objectName: "upgradePercent"
                text: SystemUpgrade.status ? `${SystemUpgrade.status.percent} %` : ""
            }
        }

        CortetsuProgressBar {
            Layout.fillWidth: true
            value: (SystemUpgrade.status?.percent ?? 0) / 100
        }

        CortetsuText {
            Layout.fillWidth: true
            readonly property var run: SystemUpgrade.status
            text: !run ? "" : run.phase === "download"
                ? [qsTr("%1 de %2").arg(UpgradeModel.size(run.bytes)).arg(UpgradeModel.size(run.download)),
                    qsTr("%1/s").arg(UpgradeModel.size(run.speed)), UpgradeModel.eta(run)].filter(Boolean).join(" · ")
                : run.step[1] > 0 && run.state === "running" ? qsTr("%1 de %2 · %3").arg(run.step[0]).arg(run.step[1]).arg(run.current)
                : qsTr("%1 paquetes · %2").arg(run.packages.length).arg(UpgradeModel.size(run.download))
            elide: Text.ElideRight
            opacity: 0.8
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: (SystemUpgrade.status?.reboot.length ?? 0) > 0 && SystemUpgrade.status?.state === "done"
            text: qsTr("Reinicia para usar: %1").arg((SystemUpgrade.status?.reboot ?? []).join(", "))
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: (SystemUpgrade.status?.pacnew.length ?? 0) > 0
            text: qsTr("Revisa estos archivos .pacnew: %1").arg((SystemUpgrade.status?.pacnew ?? []).join(", "))
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: SystemUpgrade.stale
            text: qsTr("El estado no cambia desde hace más de 30 s. Registro: /var/log/cortetsu-update.log")
            wrapMode: Text.Wrap
        }
    }
}
