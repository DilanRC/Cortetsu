pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../../services"
import "../.."
import "../controls"

// The user's own scripts (`cortetsu-hook`): whether they run, which ones there
// are, and why one of them does not.
SettingsGroup {
    id: root

    objectName: "hooks"
    title: qsTr("Tus scripts")
    icon: "terminal"
    detail: qsTr("Ejecuta lo que dejes en la carpeta de cada evento: context.d, theme.d, monitors.d, job.d y update.d")

    property var scripts: []
    property string folder: ""
    property string failure: ""

    SettingToggleRow {
        objectName: "hooksEnabled"
        title: qsTr("Ejecutar mis scripts")
        detail: qsTr("Al cambiar de contexto, de tema o de monitores y al terminar una actualización. Cada uno tiene 30 segundos y no detiene el escritorio. job.d necesita además «Avisar al terminar una orden larga»")
        detailMaxLines: 4
        checked: CortetsuConfig.hooks
        onToggled: enabled => {
            CortetsuConfig.hooks = enabled;
            CortetsuConfig.save();
            reader.running = enabled;
        }
    }
    SettingActionRow {
        objectName: "hooksFolder"
        visible: CortetsuConfig.hooks
        title: root.failure !== "" ? qsTr("No se pudieron leer") : root.scripts.length === 0 ? qsTr("Todavía no hay ninguno") : qsTr("Carpeta de los scripts")
        detail: root.failure || root.folder
        status: root.failure !== "" ? "error" : ""
        actionLabel: qsTr("Abrir")
        actionIcon: "folder_open"
        disabled: root.folder === ""
        onActivated: CortetsuProcessLauncher.openUri(root.folder)
    }
    Repeater {
        model: CortetsuConfig.hooks ? root.scripts : []
        delegate: SettingValueRow {
            required property var modelData
            objectName: "hookRow"
            title: `${modelData.event}.d/${modelData.name}`
            value: modelData.state === "ready" ? qsTr("Se ejecuta") : modelData.state === "off" ? qsTr("Apagado") : qsTr("Rechazado")
            detail: modelData.state === "refused" ? modelData.reason : modelData.state === "off" ? qsTr("No tiene permiso de ejecución") : ""
            attention: modelData.state === "refused"
        }
    }

    // startup inventory: cortetsu:settings-hooks (while this page is open)
    Process {
        id: reader
        running: CortetsuConfig.hooks
        command: ["cortetsu-hook", "list"]
        stdout: StdioCollector { id: answer }
        onExited: code => {
            try {
                const read = JSON.parse(answer.text);
                root.scripts = read.hooks;
                root.folder = read.folder;
                root.failure = "";
            } catch (error) {
                root.failure = qsTr("cortetsu-hook terminó con el código %1").arg(code);
            }
        }
    }
}
