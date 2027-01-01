pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../services"
import "../.."
import "../controls"

// What the clipboard history keeps and from whom it keeps nothing. Clipse holds
// the list of excluded applications; ClipboardGuard asks and orders.
SettingsGroup {
    id: root

    objectName: "clipboardPrivacy"
    layoutMode: "boxed"
    title: qsTr("Historial del portapapeles")
    icon: "content_paste"
    detail: qsTr("Se guarda en ~/.config/clipse, sin cifrar. Lo que un gestor de contraseñas marca como secreto no entra")

    readonly property var status: ClipboardGuard.status
    readonly property bool known: status !== null && status.known
    readonly property var excluded: Array.from(status?.excluded ?? [])
    readonly property var open: Array.from(new Set(CortetsuHypr.toplevels.values.map(client => client.wayland?.appId ?? "")))
        .filter(id => id.length > 1).map(id => ({ id, name: DesktopEntries.heuristicLookup(id)?.name ?? id, rule: root.ruleFor(id) }))
        .sort((a, b) => a.name.localeCompare(b.name))

    // As clipse compares: a piece of the class, in any case.
    function ruleFor(windowClass: string): string {
        return root.excluded.find(rule => rule !== "" && windowClass.toLowerCase().includes(String(rule).toLowerCase())) ?? "";
    }

    Component.onCompleted: ClipboardGuard.refresh()

    SettingToggleRow {
        objectName: "clipboardKeep"
        title: qsTr("Guardar lo que copio")
        detail: root.status === null ? "" : root.status.watcher === "clipse" ? qsTr("Se puede pausar desde el próximo inicio de sesión: a este lo vigila clipse directamente")
            : root.status.watcher === "mixed" ? qsTr("Se puede pausar desde el próximo inicio de sesión: clipse vigila por su cuenta una parte de lo que copias")
            : root.status.watcher === "partial" ? (root.status.kinds?.text === "none" ? qsTr("Solo se guardan las imágenes: falta quien vigile el texto. Vuelve al cerrar y abrir sesión")
                : qsTr("Solo se guarda el texto: falta quien vigile las imágenes. Vuelve al cerrar y abrir sesión"))
            : root.status.watcher === "none" ? qsTr("Ahora nada lo guarda: clipse no está en marcha")
            : checked ? qsTr("Apagarlo lo deja en pausa hasta que lo enciendas o cierres sesión") : qsTr("En pausa: copiar y pegar funciona, pero nada nuevo entra en el historial")
        detailMaxLines: 3
        checked: root.status !== null && !ClipboardGuard.paused && root.status.watcher !== "none"
        disabled: ClipboardGuard.busy || (!["cortetsu", "partial"].includes(root.status?.watcher) && !ClipboardGuard.paused)
        status: ClipboardGuard.failure !== "" ? "error" : ""
        statusText: ClipboardGuard.failure
        onToggled: value => value ? ClipboardGuard.resume() : ClipboardGuard.pause(0)
    }
    SettingValueRow {
        objectName: "clipboardCount"
        title: qsTr("Guardados")
        detail: !root.known ? "" : root.status.deleteAfter > 0 ? qsTr("Hasta %1; se borran a los %2 s").arg(root.status.limit).arg(root.status.deleteAfter)
            : qsTr("Hasta %1, sin fecha de borrado. En el portapapeles, E borra uno a los 10 minutos").arg(root.status.limit ?? "?")
        value: !root.known ? qsTr("Sin información") : qsTr("%1, %2 con imagen").arg(root.status.count).arg(root.status.images)
    }
    SettingValueRow {
        objectName: "clipboardLost"
        visible: ClipboardGuard.loss !== ""
        title: ClipboardGuard.loss
        detail: qsTr("Si no has copiado otra cosa, aún puedes pegarlo. Cópialo otra vez para que entre en el historial")
        detailMaxLines: 3
        value: ""
    }
    SettingActionRow {
        objectName: "clipboardWaiting"
        visible: ClipboardGuard.waiting !== ""
        title: qsTr("Caducidad pendiente")
        detail: qsTr("%1 sin borrar: %2").arg(root.status?.overdue ?? 0).arg(ClipboardGuard.waiting)
        detailMaxLines: 3
        actionLabel: qsTr("Reintentar")
        actionDisabled: ClipboardGuard.busy
        onActivated: ClipboardGuard.sweep()
    }
    SettingValueRow {
        objectName: "clipboardExcluded"
        title: qsTr("Aplicaciones excluidas")
        detail: qsTr("%1. Se mira la ventana que está delante al copiar: si copia un programa en segundo plano o una web, no se reconoce, y entonces lo seguro es la pausa").arg(root.excluded.join(", ") || qsTr("Ninguna"))
        detailMaxLines: 6
        value: root.status === null || root.status.excluded === null ? qsTr("Sin información") : String(root.excluded.length)
    }
    Repeater {
        model: ScriptModel {
            values: root.open
            objectProp: "id"
        }
        delegate: SettingToggleRow {
            required property var modelData
            objectName: `clipboardExclude-${modelData.id}`
            title: qsTr("Guardar lo que copio en %1").arg(modelData.name)
            // Someone else's rule, wider than this window, is not undone here.
            readonly property bool wider: modelData.rule !== "" && modelData.rule.toLowerCase() !== modelData.id.toLowerCase()
            detail: wider ? qsTr("La excluye «%1»").arg(modelData.rule) : ""
            checked: modelData.rule === ""
            disabled: wider || ClipboardGuard.busy || !root.status || root.status.excluded === null
            onToggled: keep => ClipboardGuard.exclude(modelData.id, !keep)
        }
    }
}
