pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../controls"

// What xdg-desktop-portal remembers having allowed. Read only: the portal asks,
// and an application outside a sandbox does not have to ask it.
SettingsGroup {
    id: root

    objectName: "permissions"
    title: qsTr("Permisos concedidos")
    icon: "verified_user"
    detail: qsTr("Los que recuerda el portal del escritorio. Una aplicación instalada fuera de Flatpak puede no pedirlos, así que no estar aquí no prueba que no acceda")

    // { known, grants: [{ table, what, app, state }] }, or null while unread.
    property var answer: null

    function resource(grant: var): string {
        return ({ camera: qsTr("Cámara"), microphone: qsTr("Micrófono"), speakers: qsTr("Altavoces") })[grant.what]
            ?? ({ devices: qsTr("Dispositivo"), location: qsTr("Ubicación"), screencast: qsTr("Compartir pantalla"), "remote-desktop": qsTr("Control remoto"),
                screenshot: qsTr("Capturas"), background: qsTr("Seguir en segundo plano"), notifications: qsTr("Avisos") })[grant.table] ?? grant.table;
    }

    // startup inventory: cortetsu:settings-permissions (while this page is open)
    Process {
        id: reader
        running: true
        command: ["cortetsu-privacy", "permissions"]
        stdout: StdioCollector { id: said }
        // Whatever fails, nothing is known: never «ninguno».
        onExited: code => root.answer = code === 0 ? JSON.parse(said.text) : { known: false, grants: [] }
    }

    SettingActionRow {
        objectName: "permissionsRead"
        title: root.answer === null ? qsTr("Leyendo…") : !root.answer.known ? qsTr("Sin información")
            : root.answer.grants.length === 0 ? qsTr("El portal no recuerda ninguno")
            : root.answer.grants.length === 1 ? qsTr("1 permiso") : qsTr("%1 permisos").arg(root.answer.grants.length)
        detail: root.answer !== null && !root.answer.known ? qsTr("El portal no contesta, así que no se sabe qué hay concedido") : ""
        actionLabel: qsTr("Volver a leer")
        actionIcon: "refresh"
        actionDisabled: reader.running
        onActivated: reader.running = true
    }
    Repeater {
        model: root.answer?.grants ?? []
        delegate: SettingValueRow {
            required property var modelData
            objectName: "permission"
            title: modelData.app === "" ? qsTr("Aplicaciones del sistema") : DesktopEntries.heuristicLookup(modelData.app)?.name ?? modelData.app
            detail: root.resource(modelData)
            value: modelData.state === "allowed" ? qsTr("Permitido") : modelData.state === "denied" ? qsTr("Denegado") : qsTr("Pregunta")
        }
    }
}
