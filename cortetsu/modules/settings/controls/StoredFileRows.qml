pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

// What to do when a library of the user's could not be read whole, or a change
// did not reach the disk. `owner` is DesktopScenes or CortetsuRules: the same
// names mean the same in both.
ColumnLayout {
    id: root

    required property var owner
    required property var disk
    // "3 escenas", for the row of what can be read.
    property string readable: ""
    readonly property bool stuck: !owner.writable && owner.state !== "loading"
    readonly property bool recoverable: owner.state === "partial"
    readonly property string copyName: disk.copy.slice(disk.copy.lastIndexOf("/") + 1)

    visible: stuck || owner.state === "failed"
    Layout.fillWidth: true
    spacing: 0

    SettingValueRow {
        objectName: "storedState"
        title: root.owner.error
        detail: root.recoverable ? qsTr("Se puede leer: %1. Omitidas: %2. Ajustadas: %3. Se muestran en solo lectura").arg(root.readable).arg(root.owner.omitted).arg(root.owner.adjusted)
            + (root.owner.note ? ". " + root.owner.note : "") : ""
        detailMaxLines: 5
        attention: true
        value: root.stuck ? qsTr("Solo lectura") : qsTr("Sin guardar")
    }
    SettingActionRow {
        objectName: "storedRetry"
        visible: root.owner.state === "failed" && root.owner.pending
        title: qsTr("El último cambio no está guardado")
        detail: qsTr("Se perderá al cerrar la sesión")
        actionLabel: qsTr("Guardar otra vez")
        onActivated: root.owner.retry()
    }
    SettingActionRow {
        objectName: "storedDiscard"
        visible: root.owner.state === "failed" && root.owner.pending
        title: qsTr("Volver a lo guardado")
        actionLabel: qsTr("Descartar el cambio")
        confirm: true
        onActivated: root.owner.discard()
    }
    SettingActionRow {
        objectName: "storedReread"
        visible: root.stuck
        title: qsTr("Volver a leer el archivo")
        detail: root.owner.pending ? qsTr("El cambio sin guardar se pierde") : qsTr("Si ya lo arreglaste")
        actionLabel: qsTr("Volver a leer")
        confirm: root.owner.pending
        onActivated: root.owner.reread()
    }
    SettingActionRow {
        objectName: "storedCopy"
        visible: root.recoverable || root.owner.state === "conflict" && root.owner.pending
        title: qsTr("Guardar copia recuperada")
        detail: root.copyName ? qsTr("Guardada al lado del original: %1").arg(root.copyName) : qsTr("Lo que se ve aquí, en un archivo nuevo. El original no se toca")
        actionLabel: qsTr("Guardar copia")
        onActivated: root.owner.saveCopy()
    }
    SettingActionRow {
        objectName: "storedAdopt"
        visible: root.recoverable || root.owner.state === "broken" || root.owner.state === "empty"
        title: root.recoverable ? qsTr("Seguir con lo que se pudo leer") : qsTr("Empezar de cero")
        detail: qsTr("El original se guarda antes al lado, con otro nombre")
        actionLabel: root.recoverable ? qsTr("Usar lo recuperado") : qsTr("Empezar")
        confirm: true
        onActivated: root.owner.adopt()
    }
}
