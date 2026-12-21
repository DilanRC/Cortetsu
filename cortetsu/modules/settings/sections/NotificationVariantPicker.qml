pragma ComponentBehavior: Bound

import QtQuick
import "../../../theme"
import "../../notifications" as Notifications
import "../controls"

// How the notification popups are drawn (SurfaceRegistry.js, components:
// notifications). No «Probar»: a real notification would land in the history.
// The previews are the real card, two at a time, so the room each density
// takes reads at a glance.
VariantPicker {
    component: "notifications"
    objectPrefix: "notificationVariant"
    title: qsTr("Estilo de los avisos")
    options: [
        { value: "standard", placement: "topRight", label: qsTr("Completos"), detail: qsTr("Título, aplicación, mensaje, imagen y acciones") },
        { value: "compact", placement: "topRight", label: qsTr("Compactos"), detail: qsTr("Dos líneas; el resto al abrirlos o al pasar el puntero") }
    ]
    previews: ({ standard: standardPreview, compact: compactPreview })

    // Sample notifications, with the fields the card reads from
    // services/NotifData.qml (keep the two aligned); a closed card fades
    // out, so `closed` stays false.
    component Sample: QtObject {
        property bool closed: false
        property int urgency: 1
        property string summary: ""
        property string appName: ""
        property string timeStr: "12:04"
        property string image: ""
        property var hints: ({})
        property string body: ""
        property var actions: []
        property bool interactionActive: false
        function setInteracting(owner, active) {}
        function lock(item) {}
        function unlock(item) {}
        function close() {}
    }
    Sample {
        id: message
        summary: qsTr("Ana")
        appName: qsTr("Mensajes")
        hints: ({ category: "im.received" })
        body: qsTr("¿Nos vemos a las cinco en la biblioteca?")
    }
    Sample {
        id: download
        summary: qsTr("Descarga terminada")
        appName: qsTr("Navegador")
        hints: ({ category: "transfer.complete" })
        body: qsTr("informe-trimestral.pdf · 2,4 MB")
    }

    component SamplePair: Column {
        id: stack
        property bool compact: false
        width: 320
        spacing: CortetsuDesign.spacingCompact
        Accessible.ignored: true
        Repeater {
            model: [message, download]
            delegate: Notifications.Notification {
                width: stack.width
                props: ({})
                expanded: false
                compact: stack.compact
                screenState: null
                activeFocusOnTab: false
            }
        }
    }
    Component {
        id: standardPreview
        SamplePair {}
    }
    Component {
        id: compactPreview
        SamplePair { compact: true }
    }
}
