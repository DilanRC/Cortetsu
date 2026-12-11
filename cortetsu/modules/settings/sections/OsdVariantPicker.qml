pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../osd" as Osd
import "../controls"

// How the volume and brightness indicator is drawn (SurfaceRegistry.js,
// components: miniOsd). «Probar» shows the real one on the focused screen
// without changing any level.
VariantPicker {
    component: "miniOsd"
    objectPrefix: "osdVariant"
    title: qsTr("Estilo del indicador")
    options: [
        { value: "capsule", placement: "top", label: qsTr("Cápsula"), detail: qsTr("Arriba, en el centro, con el nombre de lo que cambia") },
        { value: "floating", placement: "right", label: qsTr("Flotante"), detail: qsTr("Vertical, en el borde derecho, solo el nivel") },
        { value: "minimal", placement: "top", label: qsTr("Mínima"), detail: qsTr("Arriba, pequeña: el icono y la cifra, la píldora se llena") }
    ]
    previews: ({ capsule: capsulePreview, floating: floatingPreview, minimal: minimalPreview })
    tryIt: () => CortetsuShellState.previewMiniOsd("volume")
    tryTooltip: qsTr("Mostrar el indicador de volumen ahora")
    cannotTry: qsTr("No se puede mostrar ahora: hay una ventana a pantalla completa, el centro de control está abierto o ninguna pantalla tiene el foco.")

    // A sample reading, the same for all, so only the drawing differs.
    Component {
        id: capsulePreview
        Osd.MiniSlider {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
    Component {
        id: floatingPreview
        Osd.MiniFloating {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
    Component {
        id: minimalPreview
        Osd.MiniMinimal {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
}
