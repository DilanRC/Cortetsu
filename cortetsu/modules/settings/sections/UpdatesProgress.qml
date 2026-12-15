pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../services"
import "../../../components"
import "../controls"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// Progress of the native upgrade (SystemUpgrade.status): phase, percentage,
// bytes, speed and time left, the steps of «Actualizar todo», the last lines
// of its log and a cancel that waits for a safe point; then what to do after
// (reboot, new session, .pacnew). Shown while a run is known, also after
// reopening Ajustes.
SettingsGroup {
    id: root
    objectName: "upgradeProgress"
    readonly property var run: SystemUpgrade.status
    readonly property var warnings: run?.warnings ?? []
    readonly property bool hasWarnings: warnings.length > 0
    visible: !!run
    title: !run ? "" : run.state === "done" ? qsTr("Actualización terminada")
        : run.state === "failed" ? qsTr("La actualización falló")
        : run.state === "cancelled" ? qsTr("Actualización cancelada")
        : SystemUpgrade.stale ? qsTr("Sin noticias de la actualización")
        : SystemUpgrade.cancelling ? qsTr("Cancelando la actualización")
        : qsTr("Actualizando el sistema")
    icon: !run ? "" : run.state === "done" ? "check_circle" : run.state === "cancelled" ? "cancel"
        : run.state === "failed" || SystemUpgrade.stale ? "error" : "downloading"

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
                    aur: qsTr("Compilando e instalando paquetes de AUR (yay)"),
                    flatpak: qsTr("Actualizando aplicaciones Flatpak"),
                    done: root.hasWarnings ? qsTr("Terminada con avisos") : qsTr("Sistema al día"),
                    failed: root.run.error, cancelled: root.run.error
                })[root.run.phase] ?? ""
                wrapMode: root.run?.state === "running" ? Text.NoWrap : Text.Wrap
                textFormat: Text.PlainText
                elide: root.run?.state === "running" ? Text.ElideRight : Text.ElideNone
            }
            CortetsuText {
                objectName: "upgradePercent"
                visible: root.run?.state === "running"
                text: root.run ? `${root.run.percent} %` : ""
            }
        }

        CortetsuProgressBar {
            Layout.fillWidth: true
            visible: root.run?.state !== "failed" && root.run?.state !== "cancelled"
            value: (root.run?.percent ?? 0) / 100
        }

        CortetsuText {
            objectName: "upgradeSteps"
            Layout.fillWidth: true
            visible: text !== ""
            text: UpgradeModel.stepSummary(root.run)
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: root.run?.state === "running" || root.run?.state === "done"
            textFormat: Text.PlainText
            text: !root.run ? "" : ["aur", "flatpak"].includes(root.run.phase) ? root.run.current
                : root.run.phase === "download"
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
            textFormat: Text.PlainText
            visible: root.hasWarnings && root.run?.state === "done"
            text: qsTr("Una tarea posterior informó de errores. Revísalos antes de reiniciar: %1")
                .arg(root.warnings.slice(0, 3).join(" · ") + (root.warnings.length > 3 ? " " + qsTr("y %1 más").arg(root.warnings.length - 3) : ""))
            color: CortetsuDesign.colorVermillion
            wrapMode: Text.Wrap
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: (root.run?.reboot.length ?? 0) > 0 && root.run?.state !== "running"
            text: root.hasWarnings
                ? qsTr("Cuando los hayas revisado, reinicia para usar: %1").arg((root.run?.reboot ?? []).join(", "))
                : qsTr("Reinicia para usar: %1").arg((root.run?.reboot ?? []).join(", "))
            wrapMode: Text.Wrap
        }

        CortetsuText {
            objectName: "upgradeRelogin"
            Layout.fillWidth: true
            visible: (root.run?.relogin.length ?? 0) > 0 && root.run?.state !== "running"
            text: qsTr("Cierra la sesión y vuelve a entrar para usar: %1").arg((root.run?.relogin ?? []).join(", "))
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

        // The last lines of pacman, yay and flatpak; the whole log stays in
        // /var/log/cortetsu-update.log.
        ListView {
            id: logView
            objectName: "upgradeLog"
            Layout.fillWidth: true
            visible: (root.run?.log.length ?? 0) > 0
            implicitHeight: Math.min(contentHeight, 168)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.run?.log ?? []
            // A new state replaces the whole list: always show its tail.
            onModelChanged: Qt.callLater(positionViewAtEnd)
            delegate: CortetsuText {
                required property string modelData
                width: logView.width
                text: modelData
                // Output of pacman, yay and PKGBUILDs: never read as markup.
                textFormat: Text.PlainText
                textSize: CortetsuTypography.labelMediumPx
                elide: Text.ElideRight
                opacity: 0.72
            }
        }
    }

    SettingActionRow {
        objectName: "cancelUpgrade"
        visible: SystemUpgrade.running
        title: qsTr("Cancelar")
        detail: SystemUpgrade.cancelling ? qsTr("Se detendrá en cuanto sea seguro; lo instalado se queda")
            : SystemUpgrade.cancellable ? qsTr("Se detiene antes de instalar o entre paquetes de AUR; nunca a mitad de una instalación")
            : qsTr("Ahora mismo no: pacman está instalando y debe terminar")
        actionLabel: SystemUpgrade.cancelling ? qsTr("Cancelando…") : qsTr("Cancelar")
        actionIcon: "cancel"
        danger: true
        confirm: true
        actionDisabled: !SystemUpgrade.cancellable
        onActivated: SystemUpgrade.cancel()
    }
}
