pragma ComponentBehavior: Bound

import QtQuick
import "../../lock" as Lock
import "../controls"

// How the lock screen is drawn (SurfaceRegistry.js, components: lock). No
// «Probar»: trying it would lock the session. The previews are the real card
// before its first frame (`decorated: false`): the sky, widgets and probes of
// Escena are never started from Settings, only its mark, clock and field.
VariantPicker {
    component: "lock"
    objectPrefix: "lockVariant"
    title: qsTr("Estilo del bloqueo")
    previewScale: 0.25
    options: [
        { value: "standard", label: qsTr("Escena"), detail: qsTr("Marca, cielo, música, avisos y uso del equipo") },
        { value: "classic", label: qsTr("Clásico"), detail: qsTr("Reloj grande, usuario y contraseña") }
    ]
    previews: ({ standard: standardPreview, classic: classicPreview })

    // The card only reads PAM state; this one never changes and takes no keys.
    QtObject {
        id: idlePam
        property int state: 0
        property string buffer: ""
        property bool checking: false
        signal flashMsg()
    }

    component Sample: Lock.LockCard {
        width: 1280
        height: 720
        pam: idlePam
        decorated: false
        userLabel: qsTr("Usuario")
        Accessible.ignored: true
    }
    Component {
        id: standardPreview
        Sample {}
    }
    Component {
        id: classicPreview
        Sample { classic: true }
    }
}
