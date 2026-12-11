pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../switcher" as Switcher
import "../controls"

// How Alt+Tab is drawn (SurfaceRegistry.js, components: switcher). There is
// no «Probar»: the switcher holds the keyboard until Alt is let go, which
// Settings cannot do for the user.
VariantPicker {
    id: root

    component: "switcher"
    objectPrefix: "switcherVariant"
    title: qsTr("Estilo de Alt+Tab")
    options: [
        { value: "strip", label: qsTr("Tejido"), detail: qsTr("Una tarjeta por ventana, con una captura de lo que muestra") },
        { value: "icons", label: qsTr("Clásico"), detail: qsTr("Iconos en filas y el título de la elegida, sin capturas") }
    ]
    previews: ({ strip: stripPreview, icons: iconsPreview })
    // The strip is wide: under half its size, three cards fit the small screen.
    previewScale: 0.45

    // Three sample windows, the second selected, the same for both; the
    // views only read these and call these.
    QtObject {
        id: sample
        readonly property var entries: [
            { address: "0x1", class: "kitty", title: qsTr("Terminal"), monitor: "M", workspaceId: 1, workspaceName: "1", urgent: false, audio: false },
            { address: "0x2", class: "firefox", title: qsTr("Navegador"), monitor: "M", workspaceId: 2, workspaceName: "2", urgent: false, audio: true },
            { address: "0x3", class: "code", title: qsTr("Editor"), monitor: "M", workspaceId: 3, workspaceName: "3", urgent: false, audio: false }
        ]
        readonly property int index: 1
        readonly property var selected: entries[index]
        readonly property string focusedMonitor: "M"
        property var view: null
        function advance(delta: int): void {}
        function activate(position: int): void {}
    }

    Component {
        id: stripPreview
        Switcher.SwitcherStrip {
            controller: sample
            maxWidth: 1200  // past the natural width: nothing is cut, the card scales it
            Accessible.ignored: true
        }
    }
    Component {
        id: iconsPreview
        Switcher.SwitcherIcons {
            controller: sample
            maxWidth: 1200
            Accessible.ignored: true
        }
    }
}
