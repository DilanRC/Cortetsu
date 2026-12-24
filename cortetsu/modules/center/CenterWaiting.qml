import QtQuick
import "../../components"

// What a detail view shows until there is something to show: reading, or why
// not and the next step.
CortetsuStateMessage {
    id: root
    required property var center
    required property var client
    anchors.centerIn: parent
    // Whatever is declared after it (an empty board) would take its clicks.
    z: 1
    width: Math.min(420, (parent?.width ?? 420) - 32)
    visible: !!client && !client.ready
    kind: client?.kind === "error" ? "error" : "loading"
    title: client?.error ? qsTr("No se pudo leer") : qsTr("Leyendo…")
    detail: client?.error?.message ?? ""
    actionLabel: client?.error?.next?.label ?? qsTr("Reintentar")
    onActivated: root.center.follow(client?.error?.next?.action ?? "retry", client)
}
