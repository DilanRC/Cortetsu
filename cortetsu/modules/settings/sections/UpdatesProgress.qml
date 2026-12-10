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
    readonly property var warnings: run?.warnings ?? []
    readonly property bool hasWarnings: warnings.length > 0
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

        RowLayout {
            Layout.fillWidth: true
            CortetsuText {
                Layout.fillWidth: true
                text: !root.run ? "" : ({
                    sync: qsTr("Sincronizando las bases de datos"), resolve: qsTr("Resolviendo dependencias"),
                    download: qsTr("Descargando paquetes"), verify: qsTr("Verificando firmas e integridad"),
                    install: qsTr("Instalando paquetes"), hooks: qsTr("Ejecutando tareas posteriores"),
                    check: qsTr("Comprobando el resultado"),
                    done: root.hasWarnings ? qsTr("Terminada con avisos") : qsTr("Sistema al día"), failed: root.run.error
                })[root.run.phase] ?? ""
                elide: Text.ElideRight
            }
            CortetsuText {
                objectName: "upgradePercent"
                text: root.run ? `${root.run.percent} %` : ""
            }
        }

        CortetsuProgressBar {
            Layout.fillWidth: true
            value: (root.run?.percent ?? 0) / 100
        }

        CortetsuText {
            Layout.fillWidth: true
            text: !root.run ? "" : root.run.phase === "download"
                ? [qsTr("%1 de %2").arg(UpgradeModel.size(root.run.bytes)).arg(UpgradeModel.size(root.run.download)),
                    qsTr("%1/s").arg(UpgradeModel.size(root.run.speed)), UpgradeModel.eta(root.run)].filter(Boolean).join(" · ")
                : root.run.step[1] > 0 && root.run.state === "running" ? qsTr("%1 de %2 · %3").arg(root.run.step[0]).arg(root.run.step[1]).arg(root.run.current)
                : qsTr("%1 paquetes · %2").arg(root.run.packages.length).arg(UpgradeModel.size(root.run.download))
            elide: Text.ElideRight
            opacity: 0.8
        }

        CortetsuText {
            objectName: "upgradeWarnings"
            Layout.fillWidth: true
            visible: root.hasWarnings && root.run?.state === "done"
            text: qsTr("Una tarea posterior informó de errores. Revísalos antes de reiniciar: %1")
                .arg(root.warnings.slice(0, 3).join(" · ") + (root.warnings.length > 3 ? " " + qsTr("y %1 más").arg(root.warnings.length - 3) : ""))
            color: CortetsuDesign.colorVermillion
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: (root.run?.reboot.length ?? 0) > 0 && root.run?.state === "done"
            text: root.hasWarnings
                ? qsTr("Cuando los hayas revisado, reinicia para usar: %1").arg((root.run?.reboot ?? []).join(", "))
                : qsTr("Reinicia para usar: %1").arg((root.run?.reboot ?? []).join(", "))
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: (root.run?.pacnew.length ?? 0) > 0
            text: qsTr("Revisa estos archivos .pacnew: %1").arg((root.run?.pacnew ?? []).join(", "))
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
