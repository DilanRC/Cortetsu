pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import "../../../components"
import "../../../theme"
import "../controls"
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// What changed and when: every pacman transaction from pacman.log, whoever
// ran it (Ajustes, pacman, yay), newest first. A row opens to list its
// packages. Reading the log is local and quick, so it runs with the page.
SettingsGroup {
    id: root

    property var transactions: []
    property string error: ""
    property bool loaded: false
    property int shown: 8
    property var pacnew: []
    property real bootMs: 0
    property bool bootMenu: false
    readonly property var reboot: UpgradeModel.pendingReboot(transactions, bootMs)
    // The order just copied, for its button.
    property string copied: ""
    // started time of the open transaction, "" when none is open.
    property string expanded: ""

    function load(): void {
        if (!reader.running)
            reader.running = true;
    }

    function receive(text: string): void {
        try {
            const data = JSON.parse(text);
            root.transactions = Array.isArray(data.transactions) ? data.transactions : [];
            root.pacnew = Array.isArray(data.pacnew) ? data.pacnew : [];
            root.bootMs = Number(data.boot_ms) || 0;
            root.bootMenu = data.boot_menu === true;
            root.error = data.error ?? "";
        } catch (e) {
            root.error = qsTr("El historial no se pudo leer");
        }
        root.loaded = true;
    }

    // Nothing here goes back or merges by itself: the order is copied, and it
    // asks for the password where it is pasted.
    function copy(order: string): void {
        Quickshell.clipboardText = order;
        root.copied = order;
    }

    objectName: "updatesHistory"
    title: qsTr("Historial de actualizaciones")
    icon: "history"
    detail: qsTr("Desde el registro de pacman; también lo hecho con pacman o yay")
    Component.onCompleted: load()

    // startup inventory: cortetsu:settings-updates-history (with the page)
    Process {
        id: reader
        command: ["cortetsu-system-update", "history"]
        stdout: StdioCollector { id: readerOutput }
        onExited: code => code === 0 ? root.receive(readerOutput.text)
            : (root.error = qsTr("La lectura terminó con el código %1").arg(code), root.loaded = true)
    }

    SettingValueRow {
        visible: root.error !== ""
        title: qsTr("No se pudo leer el historial")
        detail: root.error
        value: qsTr("Error")
        attention: true
    }

    SettingValueRow {
        visible: root.loaded && root.error === "" && root.transactions.length === 0
        title: qsTr("Sin transacciones registradas")
    }

    SettingValueRow {
        objectName: "historyReboot"
        visible: root.reboot.length > 0
        title: qsTr("Falta reiniciar")
        detail: qsTr("Hasta entonces sigue en uso la versión anterior de: %1").arg(root.reboot.join(", "))
        attention: true
    }

    SettingActionRow {
        objectName: "historyPacnew"
        readonly property string order: UpgradeModel.MERGE_COMMAND
        visible: root.pacnew.length > 0
        title: qsTr("%n archivos de configuración por revisar", "", root.pacnew.length)
        detail: qsTr("La actualización dejó su versión nueva al lado de la tuya: %1").arg(root.pacnew.join(", "))
        actionLabel: root.copied === order ? qsTr("Copiada") : qsTr("Copiar orden")
        actionIcon: root.copied === order ? "check" : "content_copy"
        onActivated: root.copy(order)
    }

    Repeater {
        model: root.transactions.slice(0, root.shown)

        delegate: ColumnLayout {
            id: entry
            required property var modelData
            required property int index
            readonly property bool open: root.expanded === modelData.started
            readonly property date when: UpgradeModel.logTime(modelData.started) ?? new Date(NaN)
            Layout.fillWidth: true
            spacing: 0

            SettingRow {
                id: row
                objectName: "historyEntry"
                interactive: entry.modelData.changes.length > 0
                activeFocusOnTab: interactive
                leadingIcon: entry.modelData.result === "completed" ? "check_circle"
                    : entry.modelData.result === "open" ? "pending" : "error"
                title: isNaN(entry.when.getTime()) ? entry.modelData.started
                    : qsTr("%1 · %2 · %3").arg(CortetsuRegional.formatDate(entry.when, "longDay", true))
                        .arg(Qt.formatTime(entry.when, CortetsuRegional.clockPattern)).arg(UpgradeModel.origin(entry.modelData.command))
                detail: UpgradeModel.changeSummary(entry.modelData.changes)
                    + (entry.modelData.before > 0 ? qsTr(" · instantánea %1").arg(entry.modelData.before) : "")
                status: ["failed", "interrupted"].includes(entry.modelData.result) ? "error" : ""
                statusText: status === "error" ? qsTr("%1 · %2").arg(UpgradeModel.resultLabel(entry.modelData.result))
                    .arg(UpgradeModel.changeSummary(entry.modelData.changes)) : ""
                Accessible.role: Accessible.Button
                Accessible.name: `${title}. ${detail}. ${UpgradeModel.resultLabel(entry.modelData.result)}`
                Accessible.onPressAction: clicked()
                Keys.onReturnPressed: clicked()
                Keys.onSpacePressed: clicked()
                onClicked: root.expanded = entry.open ? "" : entry.modelData.started

                CortetsuIcon {
                    visible: row.interactive
                    text: entry.open ? "expand_less" : "expand_more"
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
            }

            SettingActionRow {
                objectName: "historyUndo"
                readonly property string order: entry.index === 0 ? UpgradeModel.undoCommand(root.transactions) : ""
                visible: entry.open && order !== ""
                title: qsTr("Volver a como estaba")
                detail: qsTr("La orden deshace en la raíz lo que cambió durante esta actualización y deja la instantánea %1, si snapper aún la guarda.").arg(entry.modelData.before)
                    + (root.bootMenu ? qsTr(" Si el equipo no arranca, elígela en el menú de GRUB.") : "")
                actionLabel: root.copied === order ? qsTr("Copiada") : qsTr("Copiar orden")
                actionIcon: root.copied === order ? "check" : "content_copy"
                onActivated: root.copy(order)
            }

            ListView {
                id: packages
                objectName: "historyPackages"
                visible: entry.open
                Layout.fillWidth: true
                Layout.leftMargin: CortetsuDesign.spacingSpacious
                Layout.rightMargin: CortetsuDesign.spacingCompact
                Layout.bottomMargin: CortetsuDesign.spacingCompact
                implicitHeight: visible ? Math.min(contentHeight, 280) : 0
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: entry.open ? entry.modelData.changes : []
                header: UpdatesCells {
                    header: true
                    width: packages.width
                    texts: [qsTr("Paquete"), qsTr("Antes"), qsTr("Después"), qsTr("Cambio")]
                    bottomPadding: CortetsuDesign.spacingCompact
                }
                delegate: UpdatesCells {
                    required property var modelData
                    width: packages.width
                    texts: [modelData.name, modelData.from || "—", modelData.to || "—", UpgradeModel.changeSummary([modelData]).replace(/^1 /, "")]
                    topPadding: CortetsuDesign.spacingUnit / 2
                    bottomPadding: CortetsuDesign.spacingUnit / 2
                }
            }
        }
    }

    SettingActionRow {
        visible: root.transactions.length > root.shown
        title: qsTr("%n transacciones más", "", root.transactions.length - root.shown)
        actionLabel: qsTr("Mostrar más")
        actionIcon: "expand_more"
        onActivated: root.shown += 10
    }
}
